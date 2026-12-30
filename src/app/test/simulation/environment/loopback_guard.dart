import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/environment.dart';
import '../recording/order/event_span.dart';
import '../recording/sync_book.dart';
import 'api_instances.dart';
import 'network_fault.dart';
import 'request_hold.dart';
import 'sharing/invitation_secrets.dart';
import 'sharing/sharing_gate.dart';
import 'sharing/sharing_requests.dart';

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
/// book, with the answer of the server even if a fault keeps it from the app,
/// and so do the operations of sharing.
class RedirectingApiAdapter implements HttpClientAdapter {
  RedirectingApiAdapter({
    required Uri origin,
    required this._apiInstances,
    required this._guard,
    required this._deviceName,
    required this._userName,
    required this._isOffline,
    required this._readClock,
    required this._book,
    required this._armedFault,
    required this._gate,
    required this._sharingGate,
    required this._invitationSecrets,
    required this._observeQueue,
    required this._readServerTime,
    required this._readWaitingCommandIds,
  }) : _origin = origin.origin;

  final String _origin;
  final ApiInstances _apiInstances;
  final LoopbackGuard _guard;
  final String _deviceName;
  final String _userName;
  final bool Function() _isOffline;
  final DateTime Function() _readClock;
  final SyncBook _book;
  final ArmedFault _armedFault;
  final RequestGate _gate;
  final SharingGate _sharingGate;
  final InvitationSecrets _invitationSecrets;

  /// Runs before every sync request, because one operation of the app may both
  /// write and send a command.
  final Future<void> Function() _observeQueue;
  final DateTime Function() _readServerTime;
  final Future<Set<String>> Function(String scopeId) _readWaitingCommandIds;
  final _inner = IOHttpClientAdapter();
  final _cutOff = Completer<void>();
  late final _sharingRequests = SharingRequests(
    apiInstances: _apiInstances,
    guard: _guard,
    deviceName: _deviceName,
    userName: _userName,
    book: _book,
    gate: _sharingGate,
    invitationSecrets: _invitationSecrets,
    readServerTime: _readServerTime,
    readWaitingCommandIds: _readWaitingCommandIds,
    send: (options, body, target) => _fetchWhole(
      _redirect(options, target),
      body,
      description: 'a sharing request',
    ),
  );

  /// From now on the app gets no answer to a sync request. What it already sent
  /// still reaches the server and the book.
  void cutOff() => _cutOff.complete();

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
    if (SharingRequests.covers(options)) {
      return _sharingRequests.fetch(options, requestStream, cancelFuture);
    }
    if (options.uri.path != '/v1/sync') {
      return _inner.fetch(
        _redirect(options, _apiInstances.first),
        requestStream,
        cancelFuture,
      );
    }
    final answer = _gate.pass((hold) {
      final request = _SyncRequest(
        options: options,
        body: readAll(requestStream!),
        fault: _armedFault.take(),
        hold: hold,
      );
      unawaited(cancelFuture?.then((_) => request.isCancelled = true));
      return _answer(request);
    }, carriesToken: (options.data as Map<String, Object?>)['token'] != null);
    return Future.any([
      answer,
      _cutOff.future.then((_) => throw connectionLost(options)),
    ]);
  }

  RequestOptions _redirect(RequestOptions options, Uri target) {
    final redirected = options.copyWith(baseUrl: '$target');
    if (!isLoopback(redirected.uri.host)) {
      _guard.refuse(redirected.uri);
    }
    return redirected;
  }

  bool _isGivenUp(_SyncRequest request) =>
      request.isCancelled || _cutOff.isCompleted;

  Future<ResponseBody> _answer(_SyncRequest request) async {
    final _SyncRequest(:options, :body, :fault, :hold) = request;
    // Dio refuses to hand out the body after a cancel.
    await body;
    try {
      await _observeQueue();
    } on StateError catch (error, stackTrace) {
      // The app would treat it as an ordinary failed request.
      _guard.keepRecordingFailure(error, stackTrace);
    }
    await hold?.waitAt(HoldPoint.beforeSending);
    switch (fault?.drawn.fault) {
      case null:
        return (await _exchange(request)).response;
      case NetworkFault.requestLost:
        await _confirmOnDelivery(request);
        throw connectionLost(options);
      case NetworkFault.serverUnavailable:
        await _confirmOnDelivery(request);
        return htmlAnswer(HttpStatus.badGateway);
      case NetworkFault.foreignBadRequest:
        await _confirmOnDelivery(request);
        return htmlAnswer(HttpStatus.badRequest);
      case NetworkFault.retryAfter:
        await _confirmOnDelivery(request);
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
      case NetworkFault.requestAbandoned:
        _exchange(request, isReceived: false).ignore();
        await _confirmOnDelivery(request);
        throw connectionLost(options);
      case NetworkFault.answerLost:
        await _exchange(request, isReceived: false);
        await _confirmOnDelivery(request);
        throw connectionLost(options);
      case NetworkFault.errorAfterProcessing:
        await _exchange(request, isReceived: false);
        await _confirmOnDelivery(request);
        return ResponseBody.fromString('', HttpStatus.internalServerError);
      case NetworkFault.answerTruncated:
        final (:response, :bytes) = await _exchange(request, isReceived: false);
        await _confirmOnDelivery(request);
        return response
          ..stream = Stream.value(bytes.sublist(0, bytes.length ~/ 2));
      case NetworkFault.commandFailed:
      case NetworkFault.commandAccepted:
        return _answerWithoutCommand(request);
    }
  }

  Future<void> _confirmOnDelivery(
    _SyncRequest request, {
    String? failedCommandId,
  }) async {
    await request.hold?.waitAt(HoldPoint.beforeDelivery);
    if (!_isGivenUp(request)) {
      request.fault!.confirm(failedCommandId: failedCommandId);
    }
  }

  /// The server would neither store the chosen command nor process a later one,
  /// so it does not get to see them.
  Future<ResponseBody> _answerWithoutCommand(_SyncRequest request) async {
    final _SyncRequest(:options, fault: fault!) = request;
    final data = options.data as Map<String, Object?>;
    final commands = (data['commands']! as List<Object?>)
        .cast<Map<String, Object?>>();
    final commandIds = [
      for (final command in commands) command['id']! as String,
    ];
    final index = fault.chooseCommand(commandIds);
    if (index == null) {
      return (await _exchange(request)).response;
    }
    final shortened = {...data, 'commands': commands.sublist(0, index)};
    final body = utf8.encode(jsonEncode(shortened));
    final isFailure = fault.drawn.fault == NetworkFault.commandFailed;
    final (:response, :bytes) = await _exchange(
      request,
      options: options.copyWith(
        data: shortened,
        headers: {
          ...options.headers,
          Headers.contentLengthHeader: '${body.length}',
        },
      ),
      body: body,
      failedCommand: isFailure
          ? SyncRequestCommandMapper.fromMap(commands[index])
          : null,
    );
    if (response.statusCode != HttpStatus.ok || _guard.hasRecordingFailure) {
      return response;
    }
    final commandId = commandIds[index];
    await _confirmOnDelivery(
      request,
      failedCommandId: isFailure ? commandId : null,
    );
    final status = isFailure
        ? SyncResultStatus.failed
        : SyncResultStatus.accepted;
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
  Future<WholeAnswer> _exchange(
    _SyncRequest request, {
    RequestOptions? options,
    Uint8List? body,
    SyncRequestCommand? failedCommand,
    bool isReceived = true,
  }) {
    final sent = options ?? request.options;
    final redirected = _redirect(sent, _apiInstances.nextForSync());
    final precedingCount = _book.exchanges.length;
    return _book.openExchanges.track(_deviceName, () async {
      final begin = _book.takeTick();
      final answer = await _fetchWhole(
        redirected,
        body ?? await request.body,
        description: 'a sync request',
      );
      final span = EventSpan(begin, _book.takeTick());
      await request.hold?.waitAt(HoldPoint.beforeDelivery);
      final isExperienced = isReceived && !_isGivenUp(request);
      if (!isExperienced) {
        _expectSuccess(request, answer.response.statusCode);
      }
      _record(
        sent.data,
        answer,
        isReceived: isExperienced && !(request.hold?.isAnswerOutdated ?? false),
        precedingCount: precedingCount,
        failedCommand: failedCommand,
        span: span,
      );
      return answer;
    });
  }

  /// Nobody else would notice an error of the server the app never learns of.
  void _expectSuccess(_SyncRequest request, int statusCode) {
    if (statusCode != HttpStatus.ok) {
      _guard.keepRecordingFailure(
        StateError(
          '$_deviceName: the server answered $statusCode to a request '
          '${switch (request.fault) {
            final fault? => 'with the fault ${fault.drawn.fault.name}',
            null => 'the app had given up',
          }}',
        ),
        StackTrace.current,
      );
    }
  }

  Future<WholeAnswer> _fetchWhole(
    RequestOptions options,
    Uint8List? requestBody, {
    required String description,
  }) async {
    try {
      final response = await _inner.fetch(
        options,
        requestBody == null ? null : Stream.value(requestBody),
        null,
      );
      final bytes = await readAll(response.stream);
      return (response: response..stream = Stream.value(bytes), bytes: bytes);
    } on Object catch (_, stackTrace) {
      // After a cancel nobody else would notice.
      _guard.keepRecordingFailure(
        StateError('$_deviceName: $description got no complete answer'),
        stackTrace,
      );
      rethrow;
    }
  }

  void _record(
    Object? request,
    WholeAnswer answer, {
    required bool isReceived,
    required int precedingCount,
    required SyncRequestCommand? failedCommand,
    required EventSpan span,
  }) {
    final (:response, :bytes) = answer;
    try {
      _book.record(
        deviceName: _deviceName,
        userName: _userName,
        request: request,
        statusCode: response.statusCode,
        responseBody: utf8.decode(bytes, allowMalformed: true),
        isReceived: isReceived,
        precedingCount: precedingCount,
        // This request still counts as open itself.
        isAnotherOpen: _book.openExchanges.countOf(_deviceName) > 1,
        failure: failedCommand == null
            ? null
            : (command: failedCommand, deviceTime: _readClock()),
        span: span,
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
  void close({bool force = false}) => unawaited(_closeOnceIdle(force: force));

  /// Closing would cancel a connection that is still being set up.
  Future<void> _closeOnceIdle({required bool force}) async {
    await _gate.untilIdle();
    await _sharingGate.untilIdle();
    await _book.openExchanges.untilNoneOf(_deviceName);
    _inner.close(force: force);
  }
}

typedef WholeAnswer = ({ResponseBody response, Uint8List bytes});

class _SyncRequest {
  _SyncRequest({
    required this.options,
    required this.body,
    required this.fault,
    required this.hold,
  });

  final RequestOptions options;
  final Future<Uint8List> body;
  final RoundFault? fault;
  final RequestHold? hold;

  /// Whether the app stopped waiting for the answer.
  var isCancelled = false;
}

Future<Uint8List> readAll(Stream<Uint8List> stream) async {
  final bytes = BytesBuilder();
  await stream.forEach(bytes.add);
  return bytes.takeBytes();
}

DioException offlineRefusal(RequestOptions options) =>
    DioException.connectionError(
      requestOptions: options,
      reason: 'The simulated device is offline.',
    );

DioException connectionLost(RequestOptions options) =>
    DioException.connectionError(
      requestOptions: options,
      reason: 'The simulated network lost the connection.',
    );

ResponseBody htmlAnswer(int statusCode) => ResponseBody.fromString(
  '<html><body>$statusCode</body></html>',
  statusCode,
  headers: {
    Headers.contentTypeHeader: ['text/html'],
  },
);
