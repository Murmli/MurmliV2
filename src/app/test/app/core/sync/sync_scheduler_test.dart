import 'dart:async';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/authentication.dart';
import '../../../helpers/fakes/http_client_adapter.dart';
import 'sync_test_setup.dart';
import 'test_data_types.dart';

const _writeDelay = Duration(milliseconds: 300);
const _boardId = 'board-1';

void main() {
  void schedulerTest(
    String description,
    void Function(FakeAsync async, SyncTestHarness harness) body,
  ) => test(description, () {
    fakeAsync(
      (async) => body(
        async,
        _settle(
          async,
          SyncTestHarness.start(
            clock: async.getClock(DateTime.utc(2026, 11, 26, 12)),
          ),
        ),
      ),
    );
  });

  SyncScheduler startScheduler(
    FakeAsync async,
    SyncTestHarness harness, {
    int pollIntervalSeconds = 60,
    List<Object?> scopes = const [],
  }) {
    harness.answerFirstRound(
      pollIntervalSeconds: pollIntervalSeconds,
      scopes: scopes,
    );
    final scheduler = harness.container.read(syncSchedulerProvider);
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(1));
    return scheduler;
  }

  void setSignedInAccount(SyncTestHarness harness, Account? account) =>
      harness.container.read(signedInAccountProvider.notifier).state = account;

  void setForeground(SyncTestHarness harness, bool inForeground) =>
      harness.container.read(appForegroundProvider.notifier).state =
          inForeground;

  void setNetworkAvailable(SyncTestHarness harness, bool available) =>
      harness.container.read(networkAvailableProvider.notifier).state =
          available;

  void writeNote(FakeAsync async, SyncTestHarness harness, String recordId) {
    _settle(async, harness.create(testNote, recordId, recordId));
    async.elapse(Duration.zero);
  }

  void writeHeldNote(
    FakeAsync async,
    SyncTestHarness harness,
    String recordId,
    Duration hold,
  ) {
    _settle(async, harness.create(testNote, recordId, recordId, hold: hold));
    async.elapse(Duration.zero);
  }

  void writeNoteAndWait(
    FakeAsync async,
    SyncTestHarness harness,
    String recordId,
  ) {
    writeNote(async, harness, recordId);
    async.elapse(_writeDelay);
  }

  void expectRequestsAfter(
    FakeAsync async,
    SyncTestHarness harness,
    Duration delay,
  ) {
    final requestCount = harness.server.requests.length;
    async.elapse(delay - const Duration(milliseconds: 1));
    expect(harness.server.requests, hasLength(requestCount));
    async.elapse(const Duration(milliseconds: 1));
    expect(harness.server.requests, hasLength(requestCount + 1));
  }

  void failNextRoundWithServerWait(SyncTestHarness harness, int seconds) =>
      harness.server.answerProblem(
        429,
        code: 'rate-limited',
        headers: {
          'retry-after': ['$seconds'],
        },
      );

  schedulerTest('starting signed in runs the first round', (async, harness) {
    startScheduler(async, harness);

    expect(_settle(async, harness.readState()).firstSyncCompleted, isTrue);
  });

  schedulerTest('signing in after signing out runs a round', (async, harness) {
    startScheduler(async, harness);
    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);

    harness.answerFirstRound();
    setSignedInAccount(harness, const Account(id: accountId));
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(2));
    expect(_settle(async, harness.readState()).firstSyncCompleted, isTrue);
  });

  schedulerTest('the first round after signing in waits for the account '
      'request', (async, harness) {
    startScheduler(async, harness);
    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);
    final accountResponse = Completer<ResponseBody>();
    harness.container
        .read(apiClientProvider)
        .httpClientAdapter = RecordingHttpClientAdapter(
      respond: (request) => request.path == '/v1/users/me'
          ? accountResponse.future
          : harness.server.adapter.fetch(request, null, null),
    );
    harness.answerFirstRound();

    unawaited(
      harness.container
          .read(signedInAccountProvider.notifier)
          .signInWithEmail(email: signInEmail, password: signInPassword),
    );
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(1));

    accountResponse.complete(jsonResponse({'id': accountId}));
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(2));
    expect(_settle(async, harness.readState()).firstSyncCompleted, isTrue);
  });

  schedulerTest('a write runs a round 300 ms later instead of waiting for the '
      'poll', (async, harness) {
    startScheduler(async, harness);
    harness.answerApplyingAll(token: 'second-token');

    writeNote(async, harness, 'note-a');

    expectRequestsAfter(async, harness, _writeDelay);
    expect(_settle(async, harness.readCommands()), isEmpty);
  });

  schedulerTest('writes in quick succession go out in one request 300 ms '
      'after the last one', (async, harness) {
    startScheduler(async, harness);
    harness.answerApplyingAll(token: 'second-token');

    writeNote(async, harness, 'note-a');
    async.elapse(const Duration(milliseconds: 200));
    writeNote(async, harness, 'note-b');

    expectRequestsAfter(async, harness, _writeDelay);
    expect(sentCommandIds(harness.server.requestBodies.last), hasLength(2));
  });

  schedulerTest('triggers during a round run exactly one more round right '
      'after it', (async, harness) {
    final scheduler = startScheduler(async, harness);
    final heldPoll = harness.server.answerAfterRelease(
      (_) => harness.response(token: 'second-token'),
    );
    async.elapse(const Duration(seconds: 60));
    expect(harness.server.requests, hasLength(2));

    writeNoteAndWait(async, harness, 'note-a');
    unawaited(scheduler.syncNow());
    setNetworkAvailable(harness, false);
    async.elapse(Duration.zero);
    setNetworkAvailable(harness, true);
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(2));
    harness.answerApplyingAll(token: 'third-token');

    heldPoll.release();
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(3));
    expect(_settle(async, harness.readCommands()), isEmpty);
  });

  schedulerTest('syncNow during a round runs one more round and completes '
      'after it', (async, harness) {
    final heldFirstRound = harness.server.answerAfterRelease(
      (_) => harness.response(
        token: firstToken,
        coversAllScopes: true,
        scopes: [scopeBlock(personalScopeId, fullState: true)],
      ),
    );
    final scheduler = harness.container.read(syncSchedulerProvider);
    async.elapse(Duration.zero);
    var completed = false;
    unawaited(scheduler.syncNow().then((_) => completed = true));
    harness.server.answer((_) => harness.response(token: 'second-token'));

    heldFirstRound.release();
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(2));
    expect(completed, isTrue);
  });

  schedulerTest(
    'a round with more to fetch runs the next one without waiting',
    (async, harness) {
      harness.server
        ..answer(
          (_) => harness.response(
            token: firstToken,
            coversAllScopes: true,
            hasMore: true,
            scopes: [scopeBlock(personalScopeId, fullState: true)],
          ),
        )
        ..answer((_) => harness.response(token: 'second-token'));

      harness.container.read(syncSchedulerProvider);
      async.elapse(Duration.zero);

      expect(harness.server.requests, hasLength(2));
    },
  );

  schedulerTest('a command that is only accepted waits for the next poll', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    harness.server.answer(
      (requestBody) => harness.response(
        token: 'second-token',
        results: [
          for (final commandId in sentCommandIds(requestBody))
            commandResult(commandId, 'accepted'),
        ],
      ),
    );
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));
    harness.server.answer((_) => harness.response(token: 'third-token'));

    expectRequestsAfter(async, harness, const Duration(seconds: 60));
  });

  schedulerTest('the next poll runs after the interval of the server', (
    async,
    harness,
  ) {
    startScheduler(async, harness, pollIntervalSeconds: 90);
    harness.server.answer((_) => harness.response(token: 'second-token'));

    expectRequestsAfter(async, harness, const Duration(seconds: 90));
  });

  schedulerTest('a wait asked for by the server delays the next round by '
      'exactly that time, also for writes and syncNow', (async, harness) {
    final scheduler = startScheduler(async, harness);
    failNextRoundWithServerWait(harness, 30);
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));

    writeNoteAndWait(async, harness, 'note-b');
    unawaited(scheduler.syncNow());
    async.elapse(Duration.zero);
    harness.answerApplyingAll(token: 'second-token');

    expectRequestsAfter(
      async,
      harness,
      const Duration(seconds: 30) - _writeDelay,
    );
  });

  schedulerTest('failed rounds wait a random part of 1, 2, 5, 10, 30 and '
      'then 60 seconds and start over after a completed round', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    // Requests without a scripted response fail.
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));

    for (final milliseconds in [500, 1000, 2500, 5000, 15000, 30000, 30000]) {
      expectRequestsAfter(async, harness, Duration(milliseconds: milliseconds));
    }
    harness.answerApplyingAll(token: 'second-token');
    expectRequestsAfter(async, harness, const Duration(seconds: 30));
    expect(_settle(async, harness.readCommands()), isEmpty);

    writeNoteAndWait(async, harness, 'note-b');
    expect(harness.server.requests, hasLength(11));
    expectRequestsAfter(async, harness, const Duration(milliseconds: 500));
  });

  schedulerTest('a write during the backoff waits for it', (async, harness) {
    startScheduler(async, harness);
    writeNoteAndWait(async, harness, 'note-a');
    async.elapse(const Duration(milliseconds: 100));

    writeNote(async, harness, 'note-b');

    expectRequestsAfter(async, harness, const Duration(milliseconds: 400));
  });

  schedulerTest('syncNow during the backoff runs a round at once and '
      'completes after it', (async, harness) {
    final scheduler = startScheduler(async, harness);
    writeNoteAndWait(async, harness, 'note-a');
    harness.answerApplyingAll(token: 'second-token');

    var completed = false;
    unawaited(scheduler.syncNow().then((_) => completed = true));
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(3));
    expect(completed, isTrue);
    expect(_settle(async, harness.readCommands()), isEmpty);
  });

  schedulerTest('a round without a signed-in account stops all timers', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    _settle(async, harness.core.adoptAccount(null));
    async.elapse(const Duration(seconds: 60));
    _settle(async, harness.core.adoptAccount(accountId));

    async.elapse(const Duration(hours: 1));

    expect(harness.server.requests, hasLength(1));
  });

  schedulerTest('after an unsupported app version neither writes nor polls '
      'run rounds', (async, harness) {
    startScheduler(async, harness);
    harness.server.answerProblem(403, code: 'app-version-unsupported');
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));

    writeNoteAndWait(async, harness, 'note-b');
    async.elapse(const Duration(hours: 1));

    expect(harness.server.requests, hasLength(2));
  });

  schedulerTest('signing out cancels the poll', (async, harness) {
    startScheduler(async, harness);
    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);
    _settle(async, harness.core.adoptAccount(accountId));

    async.elapse(const Duration(hours: 1));

    expect(harness.server.requests, hasLength(1));
  });

  schedulerTest('signing out cancels the running request and all timers', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    harness.server.answerAfterRelease((_) => harness.response(token: 'never'));
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));

    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);

    expect(harness.server.requests.last.cancelToken!.isCancelled, isTrue);
    _settle(async, harness.core.adoptAccount(accountId));
    async.elapse(const Duration(hours: 1));
    expect(harness.server.requests, hasLength(2));
  });

  schedulerTest('a hanging request ends after 60 seconds without a report and '
      'does not block the next round', (async, harness) {
    startScheduler(async, harness);
    harness.server.answerAfterRelease((_) => harness.response(token: 'never'));
    harness.answerApplyingAll(token: 'second-token');

    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));

    expectRequestsAfter(async, harness, const Duration(milliseconds: 60500));
    expect(_settle(async, harness.readCommands()), isEmpty);
    expect(harness.crashReporter.calls, isEmpty);
  });

  schedulerTest('in the background no round runs, and returning to the '
      'foreground runs one at once', (async, harness) {
    startScheduler(async, harness);
    setForeground(harness, false);
    async
      ..elapse(Duration.zero)
      ..elapse(const Duration(hours: 1));
    expect(harness.server.requests, hasLength(1));

    harness.server.answer((_) => harness.response(token: 'second-token'));
    setForeground(harness, true);
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(2));
  });

  schedulerTest('going to the background with waiting commands runs one last '
      'round and then no more', (async, harness) {
    startScheduler(async, harness);
    writeNote(async, harness, 'note-a');
    harness.answerApplyingAll(token: 'second-token');

    setForeground(harness, false);
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(2));
    expect(_settle(async, harness.readCommands()), isEmpty);
    async.elapse(const Duration(hours: 1));
    expect(harness.server.requests, hasLength(2));
  });

  schedulerTest('a held write runs the round at the end of its hold', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    writeHeldNote(async, harness, 'note-a', const Duration(seconds: 2));
    harness.answerApplyingAll(token: 'second-token');

    expectRequestsAfter(async, harness, const Duration(seconds: 2));
    expect(sentCommandIds(harness.server.requestBodies.last), hasLength(1));
  });

  schedulerTest('a later held write moves the round to the end of its hold', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    writeHeldNote(async, harness, 'note-a', const Duration(seconds: 2));
    async.elapse(const Duration(seconds: 1));
    writeHeldNote(async, harness, 'note-b', const Duration(seconds: 2));
    harness.answerApplyingAll(token: 'second-token');

    expectRequestsAfter(async, harness, const Duration(seconds: 2));
    expect(sentCommandIds(harness.server.requestBodies.last), hasLength(2));
  });

  schedulerTest('extending the hold moves the round to its new end', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    writeHeldNote(async, harness, 'note-a', const Duration(seconds: 2));
    async.elapse(const Duration(seconds: 1));
    harness.core.extendHold(const Duration(seconds: 2));
    async.elapse(Duration.zero);
    harness.answerApplyingAll(token: 'second-token');

    expectRequestsAfter(async, harness, const Duration(seconds: 2));
    expect(sentCommandIds(harness.server.requestBodies.last), hasLength(1));
  });

  schedulerTest('a write during a hold goes out after 300 ms and the held '
      'command at the end of its hold', (async, harness) {
    startScheduler(async, harness);
    writeHeldNote(async, harness, 'note-a', const Duration(seconds: 2));
    writeNote(async, harness, 'note-b');
    harness
      ..answerApplyingAll(token: 'second-token')
      ..answerApplyingAll(token: 'third-token');

    expectRequestsAfter(async, harness, _writeDelay);
    expectRequestsAfter(
      async,
      harness,
      const Duration(seconds: 2) - _writeDelay,
    );
    expect(
      [
        for (final requestBody in harness.server.requestBodies.skip(1))
          sentCommandIds(requestBody).length,
      ],
      [1, 1],
    );
  });

  schedulerTest('a held command whose hold ends during a round goes out '
      '300 ms after it', (async, harness) {
    final scheduler = startScheduler(async, harness);
    writeHeldNote(async, harness, 'note-a', const Duration(seconds: 2));
    async.elapse(const Duration(milliseconds: 1900));
    final heldRound = harness.server.answerAfterRelease(
      (_) => harness.response(token: 'second-token'),
    );
    unawaited(scheduler.syncNow());
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(2));
    async.elapse(const Duration(milliseconds: 200));
    harness.answerApplyingAll(token: 'third-token');

    heldRound.release();
    async.elapse(Duration.zero);

    expectRequestsAfter(async, harness, _writeDelay);
    expect(sentCommandIds(harness.server.requestBodies.last), hasLength(1));
  });

  schedulerTest('going to the background sends held commands in one last '
      'round', (async, harness) {
    startScheduler(async, harness);
    writeHeldNote(async, harness, 'note-a', const Duration(seconds: 2));
    harness.answerApplyingAll(token: 'second-token');

    setForeground(harness, false);
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(2));
    expect(_settle(async, harness.readCommands()), isEmpty);
  });

  schedulerTest('going to the background without waiting commands runs no '
      'round', (async, harness) {
    startScheduler(async, harness);

    setForeground(harness, false);
    async
      ..elapse(Duration.zero)
      ..elapse(const Duration(hours: 1));

    expect(harness.server.requests, hasLength(1));
  });

  schedulerTest('a wait asked for by the server holds across the background', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    failNextRoundWithServerWait(harness, 30);
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));
    async.elapse(const Duration(seconds: 10));

    setForeground(harness, false);
    async
      ..elapse(Duration.zero)
      ..elapse(const Duration(seconds: 10));
    harness.answerApplyingAll(token: 'second-token');
    setForeground(harness, true);
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(2));
    expectRequestsAfter(async, harness, const Duration(seconds: 10));
  });

  schedulerTest('the network returning runs a round at once, also during the '
      'backoff', (async, harness) {
    startScheduler(async, harness);
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));
    setNetworkAvailable(harness, false);
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(2));
    harness.answerApplyingAll(token: 'second-token');

    setNetworkAvailable(harness, true);
    async.elapse(Duration.zero);

    expect(harness.server.requests, hasLength(3));
    expect(_settle(async, harness.readCommands()), isEmpty);
  });

  schedulerTest('without a reported network the poll still runs', (
    async,
    harness,
  ) {
    startScheduler(async, harness);
    setNetworkAvailable(harness, false);
    harness.server.answer((_) => harness.response(token: 'second-token'));

    expectRequestsAfter(async, harness, const Duration(seconds: 60));
  });

  schedulerTest('the activity reports syncing, idle, waiting for the network, '
      'backing off, paused and stopped', (async, harness) {
    final heldFirstRound = harness.server.answerAfterRelease(
      (_) => harness.response(
        token: firstToken,
        coversAllScopes: true,
        scopes: [scopeBlock(personalScopeId, fullState: true)],
      ),
    );
    final scheduler = harness.container.read(syncSchedulerProvider);
    async.elapse(Duration.zero);
    expect(scheduler.activity.value, SyncActivity.syncing);

    heldFirstRound.release();
    async.elapse(Duration.zero);
    expect(scheduler.activity.value, SyncActivity.idle);

    writeNoteAndWait(async, harness, 'note-a');
    expect(scheduler.activity.value, SyncActivity.backingOff);

    setNetworkAvailable(harness, false);
    async.elapse(Duration.zero);
    expect(scheduler.activity.value, SyncActivity.waitingForNetwork);

    setForeground(harness, false);
    async.elapse(Duration.zero);
    expect(scheduler.activity.value, SyncActivity.paused);

    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);
    expect(scheduler.activity.value, SyncActivity.stopped);
  });

  group('syncScope', () {
    SyncScheduler startWithBoard(FakeAsync async, SyncTestHarness harness) =>
        startScheduler(
          async,
          harness,
          scopes: [
            scopeBlock(
              _boardId,
              kind: 'testBoard',
              fullState: true,
              records: [serverRecord(testBoard, _boardId, 'Board')],
            ),
          ],
        );

    void writeCard(
      FakeAsync async,
      SyncTestHarness harness,
      String recordId, {
      Duration? hold,
    }) {
      _settle(
        async,
        harness.create(
          testCard,
          recordId,
          recordId,
          scopeId: _boardId,
          hold: hold,
        ),
      );
    }

    List<bool> syncBoard(FakeAsync async, SyncScheduler scheduler) {
      final results = <bool>[];
      unawaited(scheduler.syncScope(_boardId).then(results.add));
      async.elapse(Duration.zero);
      return results;
    }

    void answerWithStatuses(
      SyncTestHarness harness,
      List<String> statuses, {
      bool hasMore = false,
    }) => harness.server.answer(
      (requestBody) => harness.response(
        token: 'token-${harness.server.requests.length}',
        hasMore: hasMore,
        results: [
          for (final (index, commandId) in sentCommandIds(requestBody).indexed)
            commandResult(commandId, statuses[index]),
        ],
      ),
    );

    List<int> sentCommandCounts(SyncTestHarness harness) => [
      for (final requestBody in harness.server.requestBodies.skip(1))
        sentCommandIds(requestBody).length,
    ];

    schedulerTest('called during a round that misses the command succeeds '
        'only after the next one', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      final runningRound = harness.server.answerAfterRelease(
        (_) => harness.response(token: 'second-token'),
      );
      unawaited(scheduler.syncNow());
      async.elapse(Duration.zero);
      writeCard(async, harness, 'card-a');
      final nextRound = harness.server.answerAfterRelease(
        (requestBody) => harness.response(
          token: 'third-token',
          results: [
            commandResult(sentCommandIds(requestBody).single, 'applied'),
          ],
        ),
      );

      final results = syncBoard(async, scheduler);
      expect(harness.server.requests, hasLength(2));
      runningRound.release();
      async.elapse(Duration.zero);
      expect(harness.server.requests, hasLength(3));
      expect(results, isEmpty);
      nextRound.release();
      async.elapse(Duration.zero);

      expect(results, [true]);
      async.elapse(const Duration(seconds: 59));
      expect(harness.server.requests, hasLength(3));
    });

    schedulerTest('called during the round that carries the command succeeds '
        'with it', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      final runningRound = harness.server.answerAfterRelease(
        (requestBody) => harness.response(
          token: 'second-token',
          results: [
            commandResult(sentCommandIds(requestBody).single, 'applied'),
          ],
        ),
      );
      async.elapse(_writeDelay);

      final results = syncBoard(async, scheduler);
      runningRound.release();
      async.elapse(Duration.zero);

      expect(results, [true]);
      expect(harness.server.requests, hasLength(2));
    });

    schedulerTest('called during a failing round gets its own round', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      final runningRound = harness.server.answerAfterRelease(
        (_) => const {},
        status: 500,
      );
      unawaited(scheduler.syncNow());
      async.elapse(Duration.zero);
      writeCard(async, harness, 'card-a');
      harness.answerApplyingAll(token: 'second-token');

      final results = syncBoard(async, scheduler);
      runningRound.release();
      async.elapse(Duration.zero);

      expect(results, [true]);
      expect(sentCommandCounts(harness), [0, 1]);
    });

    schedulerTest('called during a round after which the server asks to wait '
        'fails without another round', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      final requestArrived = Completer<void>();
      final apiClient = harness.container.read(apiClientProvider);
      apiClient.httpClientAdapter = RecordingHttpClientAdapter(
        respond: (request) async {
          await requestArrived.future;
          return harness.server.adapter.fetch(request, null, null);
        },
      );
      failNextRoundWithServerWait(harness, 30);
      unawaited(scheduler.syncNow());
      async.elapse(Duration.zero);
      writeCard(async, harness, 'card-a');

      final results = syncBoard(async, scheduler);
      expect(results, isEmpty);
      requestArrived.complete();
      async.elapse(Duration.zero);

      expect(results, [false]);
      expect(harness.server.requests, hasLength(2));
    });

    schedulerTest('a command queued during the round gets another one', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      final heldRound = harness.server.answerAfterRelease(
        (requestBody) => harness.response(
          token: 'second-token',
          results: [
            commandResult(sentCommandIds(requestBody).single, 'applied'),
          ],
        ),
      );
      harness.answerApplyingAll(token: 'third-token');

      final results = syncBoard(async, scheduler);
      writeCard(async, harness, 'card-b', hold: const Duration(seconds: 2));
      heldRound.release();
      async.elapse(Duration.zero);

      expect(results, [true]);
      expect(sentCommandCounts(harness), [1, 1]);
      expect(_settle(async, harness.readCommands()), isEmpty);
    });

    schedulerTest('succeeds without a round when nothing of the scope waits, '
        'also while the server asked to wait', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      failNextRoundWithServerWait(harness, 30);
      writeNoteAndWait(async, harness, 'note-a');
      expect(harness.server.requests, hasLength(2));

      expect(syncBoard(async, scheduler), [true]);
      expect(harness.server.requests, hasLength(2));
    });

    schedulerTest('sends the held commands of all scopes at once', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      writeHeldNote(async, harness, 'note-a', const Duration(seconds: 2));
      writeCard(async, harness, 'card-a', hold: const Duration(seconds: 2));
      harness.answerApplyingAll(token: 'second-token');

      expect(syncBoard(async, scheduler), [true]);
      expect(sentCommandCounts(harness), [2]);
    });

    schedulerTest('a held write during the round before does not keep the '
        'command back again', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      final runningRound = harness.server.answerAfterRelease(
        (_) => harness.response(token: 'second-token'),
      );
      unawaited(scheduler.syncNow());
      async.elapse(Duration.zero);
      writeCard(async, harness, 'card-a', hold: const Duration(seconds: 2));
      final results = syncBoard(async, scheduler);
      writeHeldNote(async, harness, 'note-a', const Duration(seconds: 2));
      harness.answerApplyingAll(token: 'third-token');

      runningRound.release();
      async.elapse(Duration.zero);

      expect(results, [true]);
      expect(sentCommandCounts(harness), [0, 2]);
    });

    schedulerTest('runs as many rounds as the commands need', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      _settle(
        async,
        harness.core.write((transaction) async {
          for (var index = 0; index < 501; index++) {
            await transaction.create(
              dataType: testCard,
              scopeId: _boardId,
              recordId: 'card-$index',
              fields: {testCard.field: 'card'},
            );
          }
        }),
      );
      harness
        ..answerApplyingAll(token: 'second-token')
        ..answerApplyingAll(token: 'third-token');

      expect(syncBoard(async, scheduler), [true]);
      expect(sentCommandCounts(harness), [500, 1]);
    });

    schedulerTest('goes on after a request that was too large', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      writeCard(async, harness, 'card-b');
      harness.server.answerProblem(413, code: 'request-too-large');
      harness
        ..answerApplyingAll(token: 'second-token')
        ..answerApplyingAll(token: 'third-token');

      expect(syncBoard(async, scheduler), [true]);
      expect(sentCommandCounts(harness), [2, 1, 1]);
    });

    schedulerTest('commands of other scopes do not keep it from succeeding', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      writeNote(async, harness, 'note-a');
      writeCard(async, harness, 'card-a');
      writeNote(async, harness, 'note-b');
      answerWithStatuses(harness, ['applied', 'applied', 'failed']);
      answerWithStatuses(harness, ['failed']);

      expect(syncBoard(async, scheduler), [true]);
    });

    schedulerTest('a rejected command no longer waits', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      answerWithStatuses(harness, ['rejected']);

      expect(syncBoard(async, scheduler), [true]);
    });

    for (final status in ['failed', 'accepted']) {
      schedulerTest('fails when its command stays $status and leaves the next '
          'round to the poll', (async, harness) {
        final scheduler = startWithBoard(async, harness);
        writeCard(async, harness, 'card-a');
        answerWithStatuses(harness, [status]);

        expect(syncBoard(async, scheduler), [false]);

        expect(harness.server.requests, hasLength(2));
        harness.answerApplyingAll(token: 'third-token');
        expectRequestsAfter(async, harness, const Duration(seconds: 60));
      });
    }

    schedulerTest('fails when an earlier failed command of another scope '
        'blocks its command', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeNote(async, harness, 'note-a');
      writeCard(async, harness, 'card-a');
      harness.server.answer(
        (requestBody) => harness.response(
          token: 'second-token',
          results: [commandResult(sentCommandIds(requestBody).first, 'failed')],
        ),
      );

      expect(syncBoard(async, scheduler), [false]);

      expect(harness.server.requests, hasLength(2));
      harness.answerApplyingAll(token: 'third-token');
      expectRequestsAfter(async, harness, const Duration(seconds: 60));
    });

    schedulerTest('fails with the round and leaves the next one to the '
        'backoff', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');

      // Requests without a scripted response fail.
      expect(syncBoard(async, scheduler), [false]);

      expect(harness.server.requests, hasLength(2));
      expectRequestsAfter(async, harness, const Duration(milliseconds: 500));
    });

    schedulerTest('runs a round at once during the backoff', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      async.elapse(_writeDelay);
      expect(harness.server.requests, hasLength(2));
      harness.answerApplyingAll(token: 'second-token');

      expect(syncBoard(async, scheduler), [true]);
    });

    schedulerTest('fails when the server asks to wait and while it waits', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      failNextRoundWithServerWait(harness, 30);

      expect(syncBoard(async, scheduler), [false]);
      expect(syncBoard(async, scheduler), [false]);

      expect(harness.server.requests, hasLength(2));
      harness.answerApplyingAll(token: 'second-token');
      expectRequestsAfter(async, harness, const Duration(seconds: 30));
    });

    schedulerTest('fails when the account signs out during the round', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      harness.server.answerAfterRelease(
        (_) => harness.response(token: 'never'),
      );
      final results = syncBoard(async, scheduler);
      expect(results, isEmpty);

      setSignedInAccount(harness, null);
      async.elapse(Duration.zero);

      expect(results, [false]);
      expect(_settle(async, harness.readCommands()), isEmpty);
    });

    schedulerTest('fails when another account signs in during the round', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      final heldRound = harness.server.answerAfterRelease(
        (_) => harness.response(token: 'stale'),
      );
      final results = syncBoard(async, scheduler);

      setSignedInAccount(harness, const Account(id: 'other-account'));
      async.elapse(Duration.zero);
      harness.answerFirstRound();
      heldRound.release();
      async.elapse(Duration.zero);

      expect(results, [false]);
      expect(_settle(async, harness.readState()).firstSyncCompleted, isTrue);
    });

    schedulerTest('fails when the same account signs in again while the '
        'queue is read', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      harness.answerFirstRound();
      final results = <bool>[];

      unawaited(scheduler.syncScope(_boardId).then(results.add));
      setSignedInAccount(harness, null);
      setSignedInAccount(harness, const Account(id: accountId));
      async.elapse(Duration.zero);

      expect(results, [false]);
    });

    schedulerTest('fails right after signing in again, before the data of the '
        'last stay is wiped', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      harness.answerFirstRound();
      final results = <bool>[];

      setSignedInAccount(harness, null);
      setSignedInAccount(harness, const Account(id: accountId));
      unawaited(scheduler.syncScope(_boardId).then(results.add));
      async.elapse(Duration.zero);

      expect(results, [false]);
    });

    schedulerTest('fails while signed out', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      setSignedInAccount(harness, null);
      async.elapse(Duration.zero);

      expect(syncBoard(async, scheduler), [false]);
      expect(harness.server.requests, hasLength(1));
    });

    schedulerTest('fails when the account is gone', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      harness.server.answerProblem(410, code: 'account-gone');

      expect(syncBoard(async, scheduler), [false]);
    });

    schedulerTest('fails at once when the scheduler is disposed', (
      async,
      harness,
    ) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      final heldRound = harness.server.answerAfterRelease(
        (_) => harness.response(token: 'late'),
      );
      final results = syncBoard(async, scheduler);

      harness.container.invalidate(syncSchedulerProvider);
      async.elapse(Duration.zero);

      expect(results, [false]);
      heldRound.release();
      async.elapse(Duration.zero);
    });

    schedulerTest('goes on in the background', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      final heldRound = harness.server.answerAfterRelease(
        (requestBody) => harness.response(
          token: 'second-token',
          results: [
            commandResult(sentCommandIds(requestBody).single, 'applied'),
          ],
        ),
      );
      final results = syncBoard(async, scheduler);
      writeCard(async, harness, 'card-b');
      harness.answerApplyingAll(token: 'third-token');

      setForeground(harness, false);
      async.elapse(Duration.zero);
      heldRound.release();
      async
        ..elapse(Duration.zero)
        ..elapse(const Duration(hours: 1));

      expect(results, [true]);
      expect(harness.server.requests, hasLength(3));
    });

    schedulerTest('two calls and syncNow share one round', (async, harness) {
      final scheduler = startWithBoard(async, harness);
      writeCard(async, harness, 'card-a');
      harness.answerApplyingAll(token: 'second-token');
      final results = <bool>[];

      unawaited(scheduler.syncScope(_boardId).then(results.add));
      unawaited(scheduler.syncNow());
      unawaited(scheduler.syncScope(_boardId).then(results.add));
      async.elapse(Duration.zero);

      expect(results, [true, true]);
      expect(harness.server.requests, hasLength(2));
    });
  });
}

T _settle<T>(FakeAsync async, Future<T> future) {
  T? result;
  Object? error;
  var completed = false;
  unawaited(
    future.then(
      (value) {
        result = value;
        completed = true;
      },
      onError: (Object caught) {
        error = caught;
        completed = true;
      },
    ),
  );
  async.elapse(Duration.zero);
  if (!completed) {
    throw StateError('The future did not complete without elapsing time');
  }
  if (error case final caught?) {
    throw caught;
  }
  return result as T;
}
