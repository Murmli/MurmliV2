import 'dart:async';
import 'dart:io';

import 'package:app/app/core/account_profile/account_profile.dart';
import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/auth_client_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/live/live_connection.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/authentication.dart';
import '../../../../helpers/fakes/http_client_adapter.dart';
import '../sync_test_setup.dart';
import 'sync_scheduler_test_setup.dart';

const _defaultReconnect = Duration(milliseconds: 2500);
const _firstBackoff = Duration(milliseconds: 500);
const _secondBackoff = Duration(seconds: 1);
const _streamError = SocketException('secret-error-text');

void main() {
  void answerRounds(SyncTestHarness harness, {int count = 100}) {
    for (var index = 0; index < count; index++) {
      harness.answerApplyingAll(token: 'next-token-$index');
    }
  }

  /// Runs the first round and sends the first live request, which gets the
  /// answer scripted before.
  void start(FakeAsync async, SyncTestHarness harness) {
    startScheduler(async, harness);
    answerRounds(harness);
    harness.container.read(liveConnectionProvider);
    async.elapse(Duration.zero);
    expect(harness.server.liveRequests, hasLength(1));
  }

  FakeLiveStream startConnected(FakeAsync async, SyncTestHarness harness) {
    final stream = harness.server.openLiveStream();
    start(async, harness);
    stream.sendEvent('connected');
    async.elapse(Duration.zero);
    return stream;
  }

  void expectLiveRequestsNow(
    FakeAsync async,
    SyncTestHarness harness,
    int count,
  ) {
    async.elapse(Duration.zero);
    expect(harness.server.liveRequests, hasLength(count));
  }

  void expectLiveRequestAfter(
    FakeAsync async,
    SyncTestHarness harness,
    Duration delay,
  ) {
    final requestCount = harness.server.liveRequests.length;
    async.elapse(delay - const Duration(milliseconds: 1));
    expect(harness.server.liveRequests, hasLength(requestCount));
    async.elapse(const Duration(milliseconds: 1));
    expect(harness.server.liveRequests, hasLength(requestCount + 1));
  }

  void expectNoFurtherLiveRequest(FakeAsync async, SyncTestHarness harness) {
    final requestCount = harness.server.liveRequests.length;
    async.elapse(const Duration(hours: 1));
    expect(harness.server.liveRequests, hasLength(requestCount));
  }

  void setNetworkAvailable(SyncTestHarness harness, bool available) =>
      harness.container.read(networkAvailableProvider.notifier).state =
          available;

  void answerLiveWithServerWait(SyncTestHarness harness, int seconds) =>
      harness.server.answerLiveProblem(
        429,
        code: 'rate-limited',
        headers: {
          'retry-after': ['$seconds'],
        },
      );

  RecordingHttpClientAdapter recordRenewals(
    SyncTestHarness harness,
    Future<ResponseBody> Function() respond,
  ) {
    final auth = RecordingHttpClientAdapter(respond: (_) => respond());
    harness.container.read(authClientProvider).httpClientAdapter = auth;
    return auth;
  }

  Object? sentDeviceId(SyncTestHarness harness) =>
      harness.server.liveRequests.last.headers['Murmli-Device-Id'];

  bool lastRequestCancelled(SyncTestHarness harness) =>
      harness.server.liveRequests.last.cancelToken!.isCancelled;

  SyncActivity activity(SyncTestHarness harness) =>
      harness.container.read(syncSchedulerProvider).activity.value;

  schedulerTest('going to the background without waiting commands closes the '
      'connection', (async, harness) {
    final stream = startConnected(async, harness);
    expect(stream.cancelled, isFalse);

    setForeground(harness, false);
    async.elapse(Duration.zero);

    expect(stream.cancelled, isTrue);
    expectNoFurtherLiveRequest(async, harness);
  });

  schedulerTest('signed in and in the foreground one connection carries the '
      'device ID', (async, harness) {
    startConnected(async, harness);

    expect(sentDeviceId(harness), settle(async, harness.core.deviceId()));
    expect(sentDeviceId(harness), isNotNull);
    async.elapse(const Duration(seconds: 49));
    expect(harness.server.liveRequests, hasLength(1));
  });

  schedulerTest('connected and changed each start a round', (async, harness) {
    final stream = harness.server.openLiveStream();
    start(async, harness);
    expect(harness.server.requests, hasLength(1));

    stream.sendEvent('connected');
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(2));

    stream.sendEvent('changed');
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(3));
  });

  schedulerTest('signing out closes the connection', (async, harness) {
    final stream = startConnected(async, harness);

    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);

    expect(stream.cancelled, isTrue);
    expectNoFurtherLiveRequest(async, harness);
  });

  schedulerTest('disposing the container closes the connection', (
    async,
    harness,
  ) {
    final stream = startConnected(async, harness);

    harness.container.dispose();
    async.elapse(Duration.zero);

    expect(stream.cancelled, isTrue);
    expectNoFurtherLiveRequest(async, harness);
  });

  schedulerTest('with a waiting command the background closes the connection '
      'only after the last round', (async, harness) {
    final stream = harness.server.openLiveStream();
    startScheduler(async, harness);
    harness.container.read(liveConnectionProvider);
    async.elapse(Duration.zero);
    writeNote(async, harness, 'note-a');
    final lastRound = harness.server.answerAfterRelease(
      (requestBody) => harness.response(
        token: 'last-token',
        results: [
          for (final commandId in sentCommandIds(requestBody))
            commandResult(commandId, 'applied'),
        ],
      ),
    );

    setForeground(harness, false);
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(2));
    expect(stream.cancelled, isFalse);
    lastRound.release();
    async.elapse(Duration.zero);

    expect(stream.cancelled, isTrue);
    expectNoFurtherLiveRequest(async, harness);
  });

  for (final (windowSeconds, delay) in [
    (60, const Duration(seconds: 30)),
    (null, _defaultReconnect),
  ]) {
    schedulerTest('closing with a window of $windowSeconds s reconnects after '
        'half of it', (async, harness) {
      final stream = startConnected(async, harness);

      stream.sendClosing(reconnectWindowSeconds: windowSeconds);
      async.flushMicrotasks();
      expect(stream.cancelled, isTrue);
      harness.server.openLiveStream();

      expectLiveRequestAfter(async, harness, delay);
      async.elapse(const Duration(seconds: 40));
      expect(harness.server.liveRequests, hasLength(2));
    });
  }

  schedulerTest('closing with a window of 0 s reconnects at once', (
    async,
    harness,
  ) {
    final stream = startConnected(async, harness);
    harness.server.openLiveStream();

    stream.sendClosing(reconnectWindowSeconds: 0);

    expectLiveRequestsNow(async, harness, 2);
  });

  for (final (description, end) in [
    ('an end without closing', (FakeLiveStream stream) => stream.end()),
    (
      'an error in the stream',
      (FakeLiveStream stream) => stream.fail(_streamError),
    ),
  ]) {
    schedulerTest('$description reconnects within the default window', (
      async,
      harness,
    ) {
      final stream = startConnected(async, harness);
      expect(activity(harness), SyncActivity.connected);

      end(stream);
      async.flushMicrotasks();
      expect(activity(harness), SyncActivity.idle);
      expect(lastRequestCancelled(harness), isTrue);
      harness.server.openLiveStream();

      expectLiveRequestAfter(async, harness, _defaultReconnect);
    });
  }

  schedulerTest('50 s of silence end the connection and a heartbeat prevents '
      'it', (async, harness) {
    final stream = startConnected(async, harness);
    async.elapse(const Duration(seconds: 49));
    stream.sendHeartbeat();
    async.elapse(const Duration(milliseconds: 49999));
    expect(stream.cancelled, isFalse);

    async.elapse(const Duration(milliseconds: 1));

    expect(stream.cancelled, isTrue);
    harness.server.openLiveStream();
    expectLiveRequestAfter(async, harness, _defaultReconnect);
  });

  schedulerTest('the settings of the server set the silence and the window', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    harness.server.answer((_) {
      final response = harness.response(token: 'settings-token');
      return {
        ...response,
        'settings': {
          ...response['settings']! as Map<String, Object?>,
          'liveHeartbeatSeconds': 5,
          'liveReconnectWindowSeconds': 20,
        },
      };
    });
    answerRounds(harness);
    final stream = harness.server.openLiveStream();
    harness.container.read(liveConnectionProvider);
    async.elapse(Duration.zero);
    stream.sendEvent('connected');
    async.elapse(Duration.zero);
    stream.sendHeartbeat();

    async.elapse(const Duration(milliseconds: 9999));
    expect(stream.cancelled, isFalse);
    async.elapse(const Duration(milliseconds: 1));
    expect(stream.cancelled, isTrue);

    harness.server.openLiveStream();
    expectLiveRequestAfter(async, harness, const Duration(seconds: 10));
  });

  for (final (status, code) in [
    (429, 'rate-limited'),
    (503, 'service-unavailable'),
  ]) {
    schedulerTest('$status with Retry-After waits exactly that long while '
        'rounds poll every minute', (async, harness) {
      harness.server.answerLiveProblem(
        status,
        code: code,
        headers: {
          'retry-after': ['300'],
        },
      );
      start(async, harness);
      final roundCount = harness.server.requests.length;
      harness.server.openLiveStream();

      expectLiveRequestAfter(async, harness, const Duration(seconds: 300));
      expect(harness.server.requests, hasLength(roundCount + 5));
    });
  }

  schedulerTest('neither the network nor the foreground shortens a wait asked '
      'for by the server', (async, harness) {
    answerLiveWithServerWait(harness, 300);
    start(async, harness);
    async.elapse(const Duration(seconds: 60));

    setNetworkAvailable(harness, false);
    async.elapse(Duration.zero);
    setNetworkAvailable(harness, true);
    expectLiveRequestsNow(async, harness, 1);
    setForeground(harness, false);
    async.elapse(const Duration(seconds: 100));
    setForeground(harness, true);
    expectLiveRequestsNow(async, harness, 1);
    harness.server.openLiveStream();

    expectLiveRequestAfter(async, harness, const Duration(seconds: 140));
  });

  schedulerTest('a wait asked for by the server that ended in the background '
      'connects at once in the foreground', (async, harness) {
    answerLiveWithServerWait(harness, 300);
    start(async, harness);
    setForeground(harness, false);
    async.elapse(const Duration(seconds: 301));
    expect(harness.server.liveRequests, hasLength(1));
    harness.server.openLiveStream();

    setForeground(harness, true);

    expectLiveRequestsNow(async, harness, 2);
  });

  schedulerTest('failed attempts follow the backoff until connected resets '
      'it', (async, harness) {
    harness.server
      ..failLiveWith(_streamError)
      ..answerLiveProblem(400)
      ..answerLiveProblem(500)
      ..answerLiveProblem(429, code: 'rate-limited')
      ..answerLiveProblem(503, code: 'service-unavailable');
    final unconnected = harness.server.openLiveStream()..end();
    harness.server.failLiveWith(_streamError);
    start(async, harness);

    for (final milliseconds in [500, 1000, 2500, 5000, 15000, 30000]) {
      expectLiveRequestAfter(
        async,
        harness,
        Duration(milliseconds: milliseconds),
      );
    }
    expect(unconnected.cancelled, isTrue);
    final stream = harness.server.openLiveStream();
    expectLiveRequestAfter(async, harness, const Duration(seconds: 30));
    stream
      ..sendEvent('connected')
      ..sendClosing(reconnectWindowSeconds: 0);
    harness.server.failLiveWith(_streamError);
    expectLiveRequestsNow(async, harness, 9);
    harness.server.openLiveStream();

    expectLiveRequestAfter(async, harness, _firstBackoff);
    expect(harness.container.read(failedApiRequestTraceIdProvider), isNull);
    expect(harness.crashReporter.calls, isEmpty);
  });

  schedulerTest('closing before connected counts as a failed attempt', (
    async,
    harness,
  ) {
    final stream = harness.server.openLiveStream();
    start(async, harness);

    stream.sendClosing(reconnectWindowSeconds: 0);
    async.flushMicrotasks();
    harness.server.openLiveStream();

    expectLiveRequestAfter(async, harness, _firstBackoff);
  });

  schedulerTest('a returning network connects at once during a backoff wait', (
    async,
    harness,
  ) {
    harness.server
      ..failLiveWith(_streamError)
      ..openLiveStream();
    start(async, harness);
    setNetworkAvailable(harness, false);
    expectLiveRequestsNow(async, harness, 1);

    setNetworkAvailable(harness, true);

    expectLiveRequestsNow(async, harness, 2);
    async.elapse(const Duration(seconds: 40));
    expect(harness.server.liveRequests, hasLength(2));
  });

  schedulerTest('a returning network connects at once during a reconnect '
      'window', (async, harness) {
    final stream = startConnected(async, harness);
    setNetworkAvailable(harness, false);
    stream.sendClosing(reconnectWindowSeconds: 60);
    expectLiveRequestsNow(async, harness, 1);
    harness.server.openLiveStream();

    setNetworkAvailable(harness, true);

    expectLiveRequestsNow(async, harness, 2);
    async.elapse(const Duration(seconds: 40));
    expect(harness.server.liveRequests, hasLength(2));
  });

  schedulerTest('a returning network replaces an attempt without an answer at '
      'once', (async, harness) {
    harness.server
      ..leaveLiveUnanswered()
      ..openLiveStream();
    start(async, harness);
    setNetworkAvailable(harness, false);
    expectLiveRequestsNow(async, harness, 1);
    expect(lastRequestCancelled(harness), isFalse);

    setNetworkAvailable(harness, true);
    expectLiveRequestsNow(async, harness, 2);

    expect(harness.server.liveRequests.first.cancelToken!.isCancelled, isTrue);
    expect(lastRequestCancelled(harness), isFalse);
    async.elapse(const Duration(seconds: 49));
    expect(harness.server.liveRequests, hasLength(2));
  });

  schedulerTest('a returning network that replaces an attempt keeps the '
      'backoff', (async, harness) {
    harness.server
      ..failLiveWith(_streamError)
      ..leaveLiveUnanswered()
      ..failLiveWith(_streamError)
      ..openLiveStream();
    start(async, harness);
    setNetworkAvailable(harness, false);
    expectLiveRequestAfter(async, harness, _firstBackoff);

    setNetworkAvailable(harness, true);
    expectLiveRequestsNow(async, harness, 3);

    expectLiveRequestAfter(async, harness, _secondBackoff);
  });

  schedulerTest('without a network attempts go on and an open connection '
      'stays', (async, harness) {
    harness.server.failLiveWith(_streamError);
    start(async, harness);
    setNetworkAvailable(harness, false);
    final stream = harness.server.openLiveStream();
    expectLiveRequestAfter(async, harness, _firstBackoff);

    setNetworkAvailable(harness, true);
    async.elapse(Duration.zero);

    expect(stream.cancelled, isFalse);
    expect(harness.server.liveRequests, hasLength(2));
  });

  schedulerTest('returning to the foreground ends a backoff wait', (
    async,
    harness,
  ) {
    harness.server
      ..failLiveWith(_streamError)
      ..openLiveStream();
    start(async, harness);
    setForeground(harness, false);
    async.elapse(const Duration(hours: 1));
    expect(harness.server.liveRequests, hasLength(1));

    setForeground(harness, true);

    expectLiveRequestsNow(async, harness, 2);
  });

  schedulerTest('signing out during a wait ends it', (async, harness) {
    harness.server.failLiveWith(_streamError);
    start(async, harness);

    setSignedInAccount(harness, null);

    expectNoFurtherLiveRequest(async, harness);
  });

  schedulerTest('signing out during an attempt cancels it', (async, harness) {
    harness.server.leaveLiveUnanswered();
    start(async, harness);

    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);

    expect(lastRequestCancelled(harness), isTrue);
    expectNoFurtherLiveRequest(async, harness);
  });

  schedulerTest('401 renews the access token and repeats the request at once '
      'without reporting a failure', (async, harness) {
    final renewedToken = jsonWebTokenIssuedAt(DateTime.utc(2026, 11, 26, 12));
    recordRenewals(harness, () async => jsonResponse({'token': renewedToken}));
    harness.server
      ..answerLiveProblem(401)
      ..openLiveStream();
    startScheduler(async, harness);
    answerRounds(harness);

    harness.container.read(liveConnectionProvider);
    expectLiveRequestsNow(async, harness, 2);

    expect(
      [
        for (final request in harness.server.liveRequests)
          request.headers['Authorization'],
      ],
      ['Bearer $issuedJsonWebToken', 'Bearer $renewedToken'],
    );
    expect(harness.container.read(failedApiRequestTraceIdProvider), isNull);
    async.elapse(const Duration(seconds: 49));
    expect(harness.server.liveRequests, hasLength(2));
  });

  schedulerTest('signing out while the access token is renewed sends no '
      'further request', (async, harness) {
    final renewal = Completer<ResponseBody>();
    final auth = recordRenewals(harness, () => renewal.future);
    harness.server.answerLiveProblem(401);
    start(async, harness);
    expect(auth.requests, hasLength(1));

    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);
    renewal.complete(jsonResponse({'token': issuedJsonWebToken}));

    expectNoFurtherLiveRequest(async, harness);
  });

  schedulerTest('signing in again forgets the wait asked for by the server', (
    async,
    harness,
  ) {
    answerLiveWithServerWait(harness, 300);
    start(async, harness);
    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);
    harness.server.openLiveStream();

    setSignedInAccount(harness, const Account(id: accountId));

    expectLiveRequestsNow(async, harness, 2);
  });

  schedulerTest('account-gone runs one round and tries again only after the '
      'background', (async, harness) {
    harness.server.answerLiveProblem(410, code: 'account-gone');
    start(async, harness);
    expect(harness.server.requests, hasLength(2));
    setNetworkAvailable(harness, false);
    async.elapse(Duration.zero);
    setNetworkAvailable(harness, true);
    expectNoFurtherLiveRequest(async, harness);
    harness.server.openLiveStream();

    setForeground(harness, false);
    async.elapse(Duration.zero);
    setForeground(harness, true);

    expectLiveRequestsNow(async, harness, 2);
  });

  schedulerTest('an attempt without an answer is cancelled after 60 s and '
      'counts as failed', (async, harness) {
    harness.server
      ..leaveLiveUnanswered()
      ..failLiveWith(_streamError);
    start(async, harness);

    async.elapse(const Duration(milliseconds: 59999));
    expect(lastRequestCancelled(harness), isFalse);
    async.elapse(const Duration(milliseconds: 1));
    expect(lastRequestCancelled(harness), isTrue);

    expectLiveRequestAfter(async, harness, _firstBackoff);
    harness.server.openLiveStream();
    expectLiveRequestAfter(async, harness, _secondBackoff);
  });

  schedulerTest('switching the account during an attempt connects with the '
      'device ID of the new account', (async, harness) {
    harness.server.leaveLiveUnanswered();
    start(async, harness);
    final previousDeviceId = sentDeviceId(harness);
    final previousRequest = harness.server.liveRequests.single;
    harness.server.openLiveStream();

    setSignedInAccount(harness, const Account(id: 'other-account'));
    expectLiveRequestsNow(async, harness, 2);

    expect(previousRequest.cancelToken!.isCancelled, isTrue);
    expect(sentDeviceId(harness), settle(async, harness.core.deviceId()));
    expect(sentDeviceId(harness), isNot(previousDeviceId));
    async.elapse(const Duration(seconds: 49));
    expect(harness.server.liveRequests, hasLength(2));
  });

  schedulerTest('a changed name of the account keeps the connection', (
    async,
    harness,
  ) {
    final stream = startConnected(async, harness);

    setSignedInAccount(
      harness,
      const Account(
        id: accountId,
        profileAtSignIn: AccountProfile(
          displayName: 'Changed',
          displayNameConfirmed: true,
        ),
      ),
    );
    async.elapse(Duration.zero);

    expect(stream.cancelled, isFalse);
    expect(harness.server.liveRequests, hasLength(1));
    expect(activity(harness), SyncActivity.connected);
  });

  schedulerTest('switching the account forgets that the previous one was '
      'connected', (async, harness) {
    startConnected(async, harness);
    expect(activity(harness), SyncActivity.connected);
    harness.server.openLiveStream();

    setSignedInAccount(harness, const Account(id: 'other-account'));
    expectLiveRequestsNow(async, harness, 2);

    expect(activity(harness), SyncActivity.idle);
  });

  schedulerTest('closing that arrives after the app closed the connection has '
      'no effect', (async, harness) {
    final stream = startConnected(async, harness);
    final replacement = harness.server.openLiveStream();

    stream.sendClosing(reconnectWindowSeconds: 0);
    setSignedInAccount(harness, const Account(id: 'other-account'));
    expectLiveRequestsNow(async, harness, 2);
    async.elapse(const Duration(seconds: 49));

    expect(stream.cancelled, isTrue);
    expect(replacement.cancelled, isFalse);
    expect(harness.server.liveRequests, hasLength(2));
  });

  schedulerTest('the log names duration and reason but not the error', (
    async,
    harness,
  ) {
    final stream = startConnected(async, harness);
    async.elapse(const Duration(seconds: 7));

    stream.fail(_streamError);
    async.elapse(Duration.zero);

    final messages = [
      for (final log in harness.container.read(talkerProvider).history)
        log.generateTextMessage(),
    ];
    expect(messages.where((message) => message.contains('Live connection')), [
      endsWith('Live connection ended after 7 s: failed'),
    ]);
    expect(messages, everyElement(isNot(contains('secret-error-text'))));
  });
}
