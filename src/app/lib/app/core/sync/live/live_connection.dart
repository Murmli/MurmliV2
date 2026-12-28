import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:talker/talker.dart';

import '../../api/api_client_provider.dart';
import '../../api/problems/api_failure_reader.dart';
import '../../api/requests/api_request_timeout.dart';
import '../../authentication/signed_in_account_provider.dart';
import '../../logging/talker_provider.dart';
import '../../network/network_available_provider.dart';
import '../../time/clock_provider.dart';
import '../../time/retry_backoff.dart';
import '../response/sync_response_reader.dart';
import '../sync_core.dart';
import '../sync_random_provider.dart';
import '../sync_scheduler.dart';
import 'live_event.dart';
import 'live_event_reader.dart';

part 'live_connection.g.dart';

@Riverpod(keepAlive: true)
LiveConnection liveConnection(Ref ref) {
  final connection = LiveConnection(
    apiClient: ref.watch(apiClientProvider),
    core: ref.watch(syncCoreProvider),
    scheduler: ref.watch(syncSchedulerProvider),
    clock: ref.watch(appClockProvider),
    random: ref.watch(syncRandomProvider),
    talker: ref.watch(talkerProvider),
  );
  ref
    ..onDispose(connection._dispose)
    ..listen(networkAvailableProvider, (previous, available) {
      if (available && previous == false) {
        connection._onNetworkReturned();
      }
    })
    ..listen(signedInAccountProvider, (previous, next) {
      if (previous?.id != next?.id) {
        connection._changeAccount(signedIn: next != null);
      }
    });
  return connection;
}

enum _StreamEnd { announced, ended, failed, silent, closed }

class _Attempt {
  final cancelToken = CancelToken();

  /// Limits the wait for the answer, then the silence on the open stream.
  Timer? timer;
  StreamSubscription<LiveEvent>? subscription;
  DateTime? openedAt;
  var connected = false;

  // Cancelling the subscription alone would leave the socket open.
  void cancel() {
    timer?.cancel();
    unawaited(subscription?.cancel());
    cancelToken.cancel();
  }
}

/// The only caller of `/v1/sync/live`: keeps one connection open while
/// [SyncScheduler.liveConnectionWanted] and passes what arrives on to the
/// [SyncScheduler], which alone decides about rounds.
class LiveConnection {
  LiveConnection({
    required this._apiClient,
    required this._core,
    required this._scheduler,
    required this._clock,
    required this._random,
    required this._talker,
  }) : _backoff = RetryBackoff(_random) {
    _scheduler.liveConnectionWanted.addListener(_onWantedChanged);
    _connectIfDue();
  }

  final Dio _apiClient;
  final SyncCore _core;
  final SyncScheduler _scheduler;
  final Clock _clock;
  final Random _random;
  final Talker _talker;
  final RetryBackoff _backoff;
  _Attempt? _attempt;
  Timer? _waitTimer;
  DateTime? _serverWaitUntil;
  var _accountGone = false;
  var _disposed = false;

  void _onWantedChanged() {
    if (_scheduler.liveConnectionWanted.value) {
      _connectIfDue();
    } else {
      _close();
      _accountGone = false;
    }
  }

  // An attempt from before the return may hang on a dead socket.
  void _onNetworkReturned() {
    if (_attempt case final attempt? when attempt.openedAt == null) {
      _end(attempt);
    }
    _cancelWait();
    _connectIfDue();
  }

  void _changeAccount({required bool signedIn}) {
    _close();
    _accountGone = false;
    _serverWaitUntil = null;
    _backoff.reset();
    if (signedIn) {
      // The listener of syncCoreProvider may run after this one, and the
      // device ID only waits for an account change that has already begun.
      scheduleMicrotask(_connectIfDue);
    }
  }

  void _dispose() {
    _disposed = true;
    _scheduler.liveConnectionWanted.removeListener(_onWantedChanged);
    _close();
  }

  void _connectIfDue() {
    if (_disposed ||
        _accountGone ||
        _attempt != null ||
        _waitTimer != null ||
        !_scheduler.liveConnectionWanted.value) {
      return;
    }
    if (_serverWaitRemaining() case final serverWait?) {
      _connectAfter(serverWait);
    } else {
      unawaited(_connect());
    }
  }

  Future<void> _connect() async {
    final attempt = _attempt = _Attempt();
    attempt.timer = Timer(apiRequestTimeout, () => _fail(attempt));
    final response = await _request(attempt);
    if (!_isCurrent(attempt)) {
      return;
    }
    final body = response?.data;
    if (response == null || body == null) {
      _fail(attempt);
    } else if (response.statusCode == 200) {
      _listen(attempt, body);
    } else {
      final problem = await _readProblem(body);
      if (_isCurrent(attempt)) {
        _handleRejection(attempt, response, problem);
      }
    }
  }

  /// Returns `null` for an attempt without an answer. The type of the error
  /// does not tell why: a missing session also looks like a cancelled request.
  Future<Response<ResponseBody>?> _request(_Attempt attempt) async {
    try {
      final deviceId = await _core.deviceId();
      if (deviceId == null || !_isCurrent(attempt)) {
        return null;
      }
      return await _apiClient.get<ResponseBody>(
        '/v1/sync/live',
        cancelToken: attempt.cancelToken,
        options: Options(
          headers: {'Murmli-Device-Id': deviceId},
          responseType: ResponseType.stream,
          // A 401 must reach the interceptors as an error so the access
          // token can be renewed.
          validateStatus: (status) => status != 401,
          extra: {unreportedFailureKey: true},
        ),
      );
    } on Object {
      return null;
    }
  }

  Future<ReadSyncProblem?> _readProblem(ResponseBody body) async {
    try {
      return readProblemDetails(await utf8.decodeStream(body.stream));
    } on Object {
      return null;
    }
  }

  void _handleRejection(
    _Attempt attempt,
    Response<ResponseBody> response,
    ReadSyncProblem? problem,
  ) {
    switch ((response.statusCode, problem?.problem.type)) {
      case (410, '${apiProblemTypePrefix}account-gone'):
        _end(attempt);
        _accountGone = true;
        _scheduler.liveNudged();
        return;
      case (429, '${apiProblemTypePrefix}rate-limited') ||
          (503, '${apiProblemTypePrefix}service-unavailable'):
        if (readRetryAfter(response.headers) case final delay?) {
          _end(attempt);
          _serverWaitUntil = _clock.now().add(delay);
          _connectAfter(delay);
          return;
        }
    }
    _fail(attempt);
  }

  void _listen(_Attempt attempt, ResponseBody body) {
    attempt.openedAt = _clock.now();
    _restartWatchdog(attempt);
    attempt.subscription = readLiveEvents(body.stream).listen(
      (event) => _onEvent(attempt, event),
      onError: (Object _) => _endStream(attempt, _StreamEnd.failed),
      onDone: () => _endStream(attempt, _StreamEnd.ended),
    );
  }

  void _onEvent(_Attempt attempt, LiveEvent event) {
    if (!_isCurrent(attempt)) {
      return;
    }
    _restartWatchdog(attempt);
    switch (event) {
      case LiveConnected():
        attempt.connected = true;
        _backoff.reset();
        _scheduler.liveConnected();
      case LiveChanged():
        _scheduler.liveNudged();
      case LiveClosing(:final reconnectWindow):
        _endStream(
          attempt,
          _StreamEnd.announced,
          reconnectWindow: reconnectWindow,
        );
      case LiveSignOfLife():
        break;
    }
  }

  void _restartWatchdog(_Attempt attempt) {
    attempt.timer?.cancel();
    attempt.timer = Timer(
      _core.liveHeartbeat * 2,
      () => _endStream(attempt, _StreamEnd.silent),
    );
  }

  void _endStream(
    _Attempt attempt,
    _StreamEnd reason, {
    Duration? reconnectWindow,
  }) {
    if (!_isCurrent(attempt)) {
      return;
    }
    _end(attempt, reason);
    _connectAfter(
      attempt.connected
          ? (reconnectWindow ?? _core.liveReconnectWindow) *
                _random.nextDouble()
          : _backoff.nextDelay(),
    );
  }

  void _fail(_Attempt attempt) {
    if (_isCurrent(attempt)) {
      _end(attempt);
      _connectAfter(_backoff.nextDelay());
    }
  }

  void _close() {
    _cancelWait();
    if (_attempt case final attempt?) {
      _end(attempt);
    }
  }

  void _end(_Attempt attempt, [_StreamEnd reason = _StreamEnd.closed]) {
    _attempt = null;
    attempt.cancel();
    if (attempt.openedAt case final openedAt?) {
      final seconds = _clock.now().difference(openedAt).inSeconds;
      _talker.info('Live connection ended after $seconds s: ${reason.name}');
    }
    if (attempt.connected) {
      _scheduler.liveDisconnected();
    }
  }

  void _connectAfter(Duration delay) {
    _waitTimer = Timer(delay, () {
      _waitTimer = null;
      _serverWaitUntil = null;
      _connectIfDue();
    });
  }

  void _cancelWait() {
    _waitTimer?.cancel();
    _waitTimer = null;
  }

  bool _isCurrent(_Attempt attempt) => identical(attempt, _attempt);

  Duration? _serverWaitRemaining() {
    final until = _serverWaitUntil;
    if (until == null) {
      return null;
    }
    final remaining = until.difference(_clock.now());
    if (remaining <= Duration.zero) {
      _serverWaitUntil = null;
      return null;
    }
    return remaining;
  }
}
