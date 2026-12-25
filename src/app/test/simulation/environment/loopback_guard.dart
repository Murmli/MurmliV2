import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/environment.dart';
import '../recording/sync_book.dart';

/// The addresses outside this machine that a run tried to reach. The app turns
/// a refusal into an ordinary failed request, so the run has to ask here. The
/// same holds for an exchange that could not be recorded.
class LoopbackGuard {
  final violations = <Uri>[];
  (StateError, StackTrace)? _recordingFailure;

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

/// Sends the requests of the app to its API to [_target] on this machine and
/// refuses every other request. The origin the app sees stays unchanged,
/// because its interceptors compare it. The exchanges of the sync go into the
/// book.
class RedirectingApiAdapter implements HttpClientAdapter {
  RedirectingApiAdapter({
    required Uri origin,
    required this._target,
    required this._guard,
    required this._deviceName,
    required this._isOffline,
    required this._book,
  }) : _origin = origin.origin;

  final String _origin;
  final Uri _target;
  final LoopbackGuard _guard;
  final String _deviceName;
  final bool Function() _isOffline;
  final SyncBook _book;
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
    final redirected = options.copyWith(baseUrl: _target.toString());
    if (!isLoopback(redirected.uri.host)) {
      _guard.refuse(redirected.uri);
    }
    if (_isOffline()) {
      throw offlineRefusal(options);
    }
    final response = await _inner.fetch(
      redirected,
      requestStream,
      cancelFuture,
    );
    if (options.uri.path == '/v1/sync') {
      await _record(options, response);
    }
    return response;
  }

  Future<void> _record(RequestOptions options, ResponseBody response) async {
    final body = BytesBuilder();
    await response.stream.forEach(body.add);
    final bytes = body.takeBytes();
    response.stream = Stream.value(bytes);
    try {
      _book.record(
        deviceName: _deviceName,
        request: options.data,
        statusCode: response.statusCode,
        responseBody: utf8.decode(bytes, allowMalformed: true),
      );
    } on StateError catch (error, stackTrace) {
      _guard.keepRecordingFailure(error, stackTrace);
    } on Object catch (_, stackTrace) {
      // The original error may quote the body, which carries the token.
      _guard.keepRecordingFailure(
        StateError(
          '$_deviceName: the sync exchange with status ${response.statusCode} '
          'cannot be read',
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
