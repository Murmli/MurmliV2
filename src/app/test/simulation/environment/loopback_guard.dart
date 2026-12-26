import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/environment.dart';
import '../recording/sync_book.dart';
import 'api_instances.dart';
import 'network_fault.dart';

/// The addresses outside this machine that a run tried to reach. The app turns
/// a refusal into an ordinary failed request, so the run has to ask here. The
/// same holds for an exchange that could not be recorded.
class LoopbackGuard {
  final violations = <Uri>[];
  (StateError, StackTrace)? _recordingFailure;

  bool get hasRecordingFailure => _recordingFailure != null;

  Never refuse(Uri address) {
    // Without the query, so no value of a request reaches the output.
    final recorded = Uri(
      scheme: address.scheme,
      host: address.host,
      port: address.port,
      path: address.path,
    );
    violations.add(recorded);
    throw StateError('Foreign address $recorded');
  }

  void keepRecordingFailure(StateError error, StackTrace stackTrace) =>
      _recordingFailure ??= (error, stackTrace);

  void throwIfViolated() {
    if (violations.isNotEmpty) {
      fail(
        'The simulation tried to reach an address outside this machine: '
        '${violations.join(', ')}',
      );
    }
    if (_recordingFailure case (final error, final stackTrace)) {
      Error.throwWithStackTrace(error, stackTrace);
    }
  }
}

/// Refuses foreign hosts in every [HttpClient], also one that bypasses the
/// adapters of the simulation. A proxy would carry a request past this check.
class LoopbackOnlyHttpOverrides extends HttpOverrides {
  LoopbackOnlyHttpOverrides(this._guard);

  final LoopbackGuard _guard;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..findProxy = ((_) => 'DIRECT')
        ..connectionFactory = (uri, proxyHost, proxyPort) {
          if (!isLoopback(uri.host)) {
            _guard.refuse(uri);
          }
          return Socket.startConnect(uri.host, uri.port);
        };
}

/// Sends the requests of the app to its API to [_apiInstances] on this machine
/// and refuses every other request. The origin the app sees stays unchanged,
/// because its interceptors compare it. The exchanges of the sync go into the
/// book, with the answer of the server even if a fault keeps it from the app.
class RedirectingApiAdapter implements HttpClientAdapter {
  RedirectingApiAdapter({
    required Uri origin,
    required this._apiInstances,
    required this._guard,
    required this._deviceName,
    required this._isOffline,
    required this._book,
    required this._armedFault,
  }) : _origin = origin.origin;

  final String _origin;
  final ApiInstances _apiInstances;
  final LoopbackGuard _guard;
  final String _deviceName;
  final bool Function() _isOffline;
  final SyncBook _book;
  final ArmedFault _armedFault;
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.origin != _origin) {
      _guard.refuse(options.uri);
    }
    if (_isOffline()) {
      throw offlineRefusal(options);
    }
    if (options.uri.path != '/v1/sync') {
      return _inner.fetch(
        _redirect(options, _apiInstances.first),
        requestStream,
        cancelFuture,
      );
    }
    final drawn = _armedFault.take();
    if (drawn == null) {
      final (:response, bytes: _) = await _exchange(
        options,
        requestStream,
        cancelFuture,
      );
      return response;
    }
    return _fetchWithFault(drawn, options, requestStream, cancelFuture);
  }

  RequestOptions _redirect(RequestOptions options, Uri target) {
    final redirected = options.copyWith(baseUrl: '$target');
    if (!isLoopback(redirected.uri.host)) {
      _guard.refuse(redirected.uri);
    }
    return redirected;
  }

  Future<ResponseBody> _fetchWithFault(
    DrawnFault drawn,
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final fault = drawn.fault;
    switch (fault) {
      case NetworkFault.requestLost:
        _armedFault.confirm(fault);
        throw _connectionLost(options);
      case NetworkFault.serverUnavailable:
        _armedFault.confirm(fault);
        return _htmlAnswer(HttpStatus.badGateway);
      case NetworkFault.foreignBadRequest:
        _armedFault.confirm(fault);
        return _htmlAnswer(HttpStatus.badRequest);
      case NetworkFault.retryAfter:
        _armedFault.confirm(fault);
        return ResponseBody.fromString(
          jsonEncode({
            'type': 'tag:murmli.de,2026:service-unavailable',
            'status': HttpStatus.serviceUnavailable,
          }),
          HttpStatus.serviceUnavailable,
          headers: {
            Headers.contentTypeHeader: ['application/problem+json'],
            HttpHeaders.retryAfterHeader: ['${faultRetryAfter.inSeconds}'],
          },
        );
      case NetworkFault.answerLost:
      case NetworkFault.errorAfterProcessing:
      case NetworkFault.answerTruncated:
        final (:response, :bytes) = await _exchange(
          options,
          requestStream,
          cancelFuture,
          isReceived: false,
        );
        if (response.statusCode != HttpStatus.ok) {
          // The fault would hide this answer from every check.
          _guard.keepRecordingFailure(
            StateError(
              '$_deviceName: the server answered ${response.statusCode} to a '
              'request with the fault ${fault.name}',
            ),
            StackTrace.current,
          );
          return response;
        }
        _armedFault.confirm(fault);
        if (fault == NetworkFault.answerLost) {
          throw _connectionLost(options);
        }
        if (fault == NetworkFault.errorAfterProcessing) {
          return ResponseBody.fromString('', HttpStatus.internalServerError);
        }
        return response
          ..stream = Stream.value(bytes.sublist(0, bytes.length ~/ 2));
      case NetworkFault.commandFailed:
      case NetworkFault.commandAccepted:
        return _fetchWithoutCommand(
          drawn,
          options,
          requestStream,
          cancelFuture,
        );
    }
  }

  /// The server would neither store the chosen command nor process a later one,
  /// so it does not get to see them.
  Future<ResponseBody> _fetchWithoutCommand(
    DrawnFault drawn,
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final request = options.data as Map<String, Object?>;
    final commands = (request['commands']! as List<Object?>)
        .cast<Map<String, Object?>>();
    final commandIds = [
      for (final command in commands) command['id']! as String,
    ];
    final index = _armedFault.chooseCommand(drawn, commandIds);
    if (index == null) {
      final (:response, bytes: _) = await _exchange(
        options,
        requestStream,
        cancelFuture,
      );
      return response;
    }
    final shortened = {...request, 'commands': commands.sublist(0, index)};
    final body = utf8.encode(jsonEncode(shortened));
    final (:response, :bytes) = await _exchange(
      options.copyWith(
        data: shortened,
        headers: {
          ...options.headers,
          Headers.contentLengthHeader: '${body.length}',
        },
      ),
      Stream.value(body),
      cancelFuture,
    );
    if (response.statusCode != HttpStatus.ok || _guard.hasRecordingFailure) {
      return response;
    }
    final commandId = commandIds[index];
    final SyncResultStatus status;
    if (drawn.fault == NetworkFault.commandFailed) {
      status = SyncResultStatus.failed;
      _armedFault.confirmFailureOf(commandId);
    } else {
      status = SyncResultStatus.accepted;
      _armedFault.confirm(drawn.fault);
    }
    final answer = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    final extended = utf8.encode(
      jsonEncode({
        ...answer,
        'results': [
          ...answer['results']! as List<Object?>,
          {'commandId': commandId, 'status': status.name},
        ],
      }),
    );
    return response
      ..headers = {
        ...response.headers,
        Headers.contentLengthHeader: ['${extended.length}'],
      }
      ..stream = Stream.value(extended);
  }

  /// Always ends with a record, because the server may process the request. A
  /// cancel therefore never reaches the connection, only the app.
  Future<({ResponseBody response, Uint8List bytes})> _exchange(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture, {
    bool isReceived = true,
  }) {
    final redirected = _redirect(options, _apiInstances.nextForSync());
    var isCancelled = false;
    unawaited(cancelFuture?.then((_) => isCancelled = true));
    return _book.openExchanges.track(_deviceName, () async {
      final (:response, :bytes) = await _fetchWhole(redirected, requestStream);
      _record(
        options.data,
        response.statusCode,
        bytes,
        isReceived: isReceived && !isCancelled,
      );
      return (response: response, bytes: bytes);
    });
  }

  Future<({ResponseBody response, Uint8List bytes})> _fetchWhole(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
  ) async {
    try {
      final response = await _inner.fetch(options, requestStream, null);
      final body = BytesBuilder();
      await response.stream.forEach(body.add);
      final bytes = body.takeBytes();
      return (response: response..stream = Stream.value(bytes), bytes: bytes);
    } on Object catch (_, stackTrace) {
      // After a cancel nobody else would notice.
      _guard.keepRecordingFailure(
        StateError('$_deviceName: a sync request got no complete answer'),
        stackTrace,
      );
      rethrow;
    }
  }

  void _record(
    Object? request,
    int statusCode,
    Uint8List bytes, {
    required bool isReceived,
  }) {
    try {
      _book.record(
        deviceName: _deviceName,
        request: request,
        statusCode: statusCode,
        responseBody: utf8.decode(bytes, allowMalformed: true),
        isReceived: isReceived,
      );
    } on StateError catch (error, stackTrace) {
      _guard.keepRecordingFailure(error, stackTrace);
    } on Object catch (_, stackTrace) {
      // The original error may quote the body, which carries the token.
      _guard.keepRecordingFailure(
        StateError(
          '$_deviceName: the sync exchange with status $statusCode cannot be '
          'read',
        ),
        stackTrace,
      );
    }
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

DioException offlineRefusal(RequestOptions options) =>
    DioException.connectionError(
      requestOptions: options,
      reason: 'The simulated device is offline.',
    );

DioException _connectionLost(RequestOptions options) =>
    DioException.connectionError(
      requestOptions: options,
      reason: 'The simulated network lost the connection.',
    );

ResponseBody _htmlAnswer(int statusCode) => ResponseBody.fromString(
  '<html><body>$statusCode</body></html>',
  statusCode,
  headers: {
    Headers.contentTypeHeader: ['text/html'],
  },
);
