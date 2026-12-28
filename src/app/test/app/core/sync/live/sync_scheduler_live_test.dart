import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/authentication.dart';
import '../sync_test_setup.dart';
import 'sync_scheduler_test_setup.dart';

const _nudgePause = Duration(seconds: 2);
const _hold = Duration(seconds: 2);

void main() {
  void answerNextRounds(SyncTestHarness harness, int count) {
    for (var index = 0; index < count; index++) {
      harness.answerApplyingAll(token: 'next-token-$index');
    }
  }

  HeldResponse holdNextRound(SyncTestHarness harness) =>
      harness.server.answerAfterRelease(
        (requestBody) => harness.response(
          token: 'held-token',
          results: [
            for (final commandId in sentCommandIds(requestBody))
              commandResult(commandId, 'applied'),
          ],
        ),
      );

  void expectRequestsNow(FakeAsync async, SyncTestHarness harness, int count) {
    async.elapse(Duration.zero);
    expect(harness.server.requests, hasLength(count));
  }

  void connect(
    FakeAsync async,
    SyncTestHarness harness,
    SyncScheduler scheduler,
  ) {
    final requestCount = harness.server.requests.length;
    answerNextRounds(harness, 1);
    scheduler.liveConnected();
    expectRequestsNow(async, harness, requestCount + 1);
  }

  List<bool> recordWanted(SyncScheduler scheduler) {
    final values = <bool>[];
    scheduler.liveConnectionWanted.addListener(
      () => values.add(scheduler.liveConnectionWanted.value),
    );
    return values;
  }

  schedulerTest('a nudge while idle runs a round at once', (async, harness) {
    final scheduler = startScheduler(async, harness);
    answerNextRounds(harness, 1);

    scheduler.liveNudged();

    expectRequestsNow(async, harness, 2);
  });

  schedulerTest('nudges within 2 s after a nudged round share one round at '
      'the end of the 2 s', (async, harness) {
    final scheduler = startScheduler(async, harness);
    answerNextRounds(harness, 2);
    scheduler.liveNudged();
    expectRequestsNow(async, harness, 2);

    for (var index = 0; index < 5; index++) {
      async.elapse(const Duration(milliseconds: 100));
      scheduler.liveNudged();
    }

    expectRequestsAfter(
      async,
      harness,
      _nudgePause - const Duration(milliseconds: 500),
    );
    async.elapse(const Duration(seconds: 59));
    expect(harness.server.requests, hasLength(3));
  });

  schedulerTest('a nudge 2 s after a nudged round runs a round at once', (
    async,
    harness,
  ) {
    final scheduler = startScheduler(async, harness);
    answerNextRounds(harness, 2);
    scheduler.liveNudged();
    async.elapse(_nudgePause);
    expect(harness.server.requests, hasLength(2));

    scheduler.liveNudged();

    expectRequestsNow(async, harness, 3);
  });

  for (final (serverSeconds, expected) in [
    (60, const Duration(minutes: 10)),
    (1200, const Duration(minutes: 20)),
  ]) {
    schedulerTest('while connected a poll interval of $serverSeconds s becomes '
        '${expected.inMinutes} minutes', (async, harness) {
      final scheduler = startScheduler(async, harness);
      for (var index = 0; index < 2; index++) {
        harness.server.answer(
          (_) => harness.response(
            token: 'poll-token-$index',
            pollIntervalSeconds: serverSeconds,
          ),
        );
      }
      scheduler.liveConnected();
      expectRequestsNow(async, harness, 2);

      expectRequestsAfter(async, harness, expected);
    });
  }

  for (final sinceLastRound in const [
    Duration(seconds: 30),
    Duration(minutes: 5),
  ]) {
    schedulerTest('a disconnect ${sinceLastRound.inSeconds} s after the last '
        'round moves the poll to 60 s after it, also when repeated', (
      async,
      harness,
    ) {
      final scheduler = startScheduler(async, harness);
      connect(async, harness, scheduler);
      async.elapse(sinceLastRound);
      answerNextRounds(harness, 1);

      scheduler.liveDisconnected();
      async.elapse(const Duration(seconds: 20));
      scheduler.liveDisconnected();

      expectRequestsAfter(async, harness, const Duration(seconds: 40));
    });
  }

  schedulerTest('a disconnect during a round polls 60 s after it', (
    async,
    harness,
  ) {
    final scheduler = startScheduler(async, harness);
    connect(async, harness, scheduler);
    final heldRound = holdNextRound(harness);
    scheduler.liveNudged();
    expectRequestsNow(async, harness, 3);

    scheduler.liveDisconnected();
    heldRound.release();
    async.elapse(Duration.zero);
    answerNextRounds(harness, 1);

    expectRequestsAfter(async, harness, const Duration(seconds: 60));
  });

  schedulerTest('connecting runs a round without the pause of nudges', (
    async,
    harness,
  ) {
    final scheduler = startScheduler(async, harness);
    answerNextRounds(harness, 2);
    scheduler.liveNudged();
    expectRequestsNow(async, harness, 2);

    scheduler.liveConnected();

    expectRequestsNow(async, harness, 3);
  });

  schedulerTest('connecting during a round runs exactly one more right after '
      'it', (async, harness) {
    final scheduler = startScheduler(async, harness);
    final heldRound = holdNextRound(harness);
    unawaited(scheduler.syncNow());
    async.elapse(Duration.zero);

    scheduler
      ..liveConnected()
      ..liveConnected();
    expectRequestsNow(async, harness, 2);
    answerNextRounds(harness, 1);
    heldRound.release();

    expectRequestsNow(async, harness, 3);
    async.elapse(const Duration(minutes: 9));
    expect(harness.server.requests, hasLength(3));
  });

  schedulerTest('during the backoff neither a nudge nor connecting starts an '
      'earlier round', (async, harness) {
    final scheduler = startScheduler(async, harness);
    // Requests without a scripted response fail.
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));

    scheduler
      ..liveNudged()
      ..liveConnected()
      ..liveNudged();
    answerNextRounds(harness, 1);

    expectRequestsAfter(async, harness, const Duration(milliseconds: 500));
    async.elapse(const Duration(minutes: 9));
    expect(harness.server.requests, hasLength(3));
  });

  schedulerTest('while the server asked to wait neither a nudge nor connecting '
      'starts an earlier round', (async, harness) {
    final scheduler = startScheduler(async, harness);
    failNextRoundWithServerWait(harness, 30);
    writeNoteAndWait(async, harness, 'note-a');
    expect(harness.server.requests, hasLength(2));

    scheduler
      ..liveNudged()
      ..liveConnected()
      ..liveNudged();
    answerNextRounds(harness, 1);

    expectRequestsAfter(async, harness, const Duration(seconds: 30));
  });

  schedulerTest('nudges during a round run exactly one more 2 s after its '
      'end', (async, harness) {
    final scheduler = startScheduler(async, harness);
    final heldRound = holdNextRound(harness);
    unawaited(scheduler.syncNow());
    async.elapse(Duration.zero);
    scheduler
      ..liveNudged()
      ..liveNudged();
    async.elapse(const Duration(seconds: 5));
    expect(harness.server.requests, hasLength(2));
    answerNextRounds(harness, 1);

    heldRound.release();
    async.elapse(Duration.zero);

    expectRequestsAfter(async, harness, _nudgePause);
    async.elapse(const Duration(seconds: 59));
    expect(harness.server.requests, hasLength(3));
  });

  schedulerTest('syncNow while a nudge waits runs at once and covers it', (
    async,
    harness,
  ) {
    final scheduler = startScheduler(async, harness);
    final heldRound = holdNextRound(harness);
    unawaited(scheduler.syncNow());
    async.elapse(Duration.zero);
    scheduler.liveNudged();
    heldRound.release();
    async.elapse(const Duration(seconds: 1));
    expect(harness.server.requests, hasLength(2));
    answerNextRounds(harness, 1);

    unawaited(scheduler.syncNow());

    expectRequestsNow(async, harness, 3);
    async.elapse(const Duration(seconds: 59));
    expect(harness.server.requests, hasLength(3));
  });

  schedulerTest('a nudge and syncNow during the same round run only one more '
      'round', (async, harness) {
    final scheduler = startScheduler(async, harness);
    final heldRound = holdNextRound(harness);
    unawaited(scheduler.syncNow());
    async.elapse(Duration.zero);
    scheduler.liveNudged();
    unawaited(scheduler.syncNow());
    answerNextRounds(harness, 1);

    heldRound.release();

    expectRequestsNow(async, harness, 3);
    async.elapse(const Duration(seconds: 59));
    expect(harness.server.requests, hasLength(3));
  });

  schedulerTest('after a nudge during a failing round only the backoff round '
      'follows', (async, harness) {
    final scheduler = startScheduler(async, harness);
    final heldRound = harness.server.answerAfterRelease(
      (_) => const {},
      status: 500,
    );
    unawaited(scheduler.syncNow());
    async.elapse(Duration.zero);
    scheduler.liveNudged();
    answerNextRounds(harness, 1);

    heldRound.release();
    async.elapse(Duration.zero);

    expectRequestsAfter(async, harness, const Duration(milliseconds: 500));
    async.elapse(const Duration(seconds: 59));
    expect(harness.server.requests, hasLength(3));
  });

  schedulerTest('a held write does not postpone the round of a waiting nudge '
      'and leaves only after its hold', (async, harness) {
    final scheduler = startScheduler(async, harness);
    answerNextRounds(harness, 3);
    scheduler.liveNudged();
    async.elapse(const Duration(seconds: 1));
    scheduler.liveNudged();
    writeHeldNote(async, harness, 'note-a', _hold);

    expectRequestsAfter(async, harness, const Duration(seconds: 1));
    expect(sentCommandIds(harness.server.requestBodies.last), isEmpty);
    expectRequestsAfter(async, harness, const Duration(seconds: 1));
    expect(sentCommandIds(harness.server.requestBodies.last), hasLength(1));
  });

  schedulerTest('a nudge during a hold runs a round at once and the held '
      'command leaves only after its hold', (async, harness) {
    final scheduler = startScheduler(async, harness);
    answerNextRounds(harness, 2);
    writeHeldNote(async, harness, 'note-a', _hold);

    scheduler.liveNudged();

    expectRequestsNow(async, harness, 2);
    expect(sentCommandIds(harness.server.requestBodies.last), isEmpty);
    expectRequestsAfter(async, harness, _hold);
    expect(sentCommandIds(harness.server.requestBodies.last), hasLength(1));
  });

  schedulerTest('the round of a waiting write covers a nudge', (
    async,
    harness,
  ) {
    final scheduler = startScheduler(async, harness);
    answerNextRounds(harness, 1);
    writeNote(async, harness, 'note-a');

    scheduler.liveNudged();

    expectRequestsAfter(async, harness, writeDelay);
    async.elapse(const Duration(seconds: 59));
    expect(harness.server.requests, hasLength(2));
  });

  schedulerTest('going to the background keeps the connection wanted until the '
      'last round ends', (async, harness) {
    final scheduler = startScheduler(async, harness);
    writeNote(async, harness, 'note-a');
    final lastRound = holdNextRound(harness);
    final values = recordWanted(scheduler);

    setForeground(harness, false);
    expectRequestsNow(async, harness, 2);
    expect(scheduler.liveConnectionWanted.value, isTrue);
    lastRound.release();
    async.elapse(Duration.zero);

    expect(values, [false]);
  });

  schedulerTest('going to the background without waiting commands ends the '
      'connection after the check', (async, harness) {
    final scheduler = startScheduler(async, harness);
    final values = recordWanted(scheduler);

    setForeground(harness, false);
    expect(values, isEmpty);
    async.elapse(Duration.zero);

    expect(values, [false]);
    expect(harness.server.requests, hasLength(1));
  });

  schedulerTest('returning to the foreground during the last round keeps the '
      'connection wanted throughout', (async, harness) {
    final scheduler = startScheduler(async, harness);
    writeNote(async, harness, 'note-a');
    final lastRound = holdNextRound(harness);
    final values = recordWanted(scheduler);
    setForeground(harness, false);
    expectRequestsNow(async, harness, 2);
    answerNextRounds(harness, 1);

    setForeground(harness, true);
    async.elapse(Duration.zero);
    lastRound.release();

    expectRequestsNow(async, harness, 3);
    expect(values, isEmpty);
    expect(scheduler.liveConnectionWanted.value, isTrue);
  });

  schedulerTest('syncNow in the background does not ask for a connection', (
    async,
    harness,
  ) {
    final scheduler = startScheduler(async, harness);
    setForeground(harness, false);
    async.elapse(Duration.zero);
    final values = recordWanted(scheduler);
    answerNextRounds(harness, 1);

    unawaited(scheduler.syncNow());

    expectRequestsNow(async, harness, 2);
    expect(values, isEmpty);
  });

  schedulerTest('in the background nudges and connecting run no round', (
    async,
    harness,
  ) {
    final scheduler = startScheduler(async, harness);
    answerNextRounds(harness, 1);
    scheduler.liveNudged();
    async.elapse(const Duration(seconds: 1));
    scheduler.liveNudged();
    setForeground(harness, false);
    async.elapse(Duration.zero);

    scheduler
      ..liveNudged()
      ..liveConnected();
    async.elapse(const Duration(hours: 1));

    expect(harness.server.requests, hasLength(2));
  });

  schedulerTest('signing out ends the connection at once and signing in asks '
      'for it again', (async, harness) {
    final scheduler = startScheduler(async, harness);
    connect(async, harness, scheduler);
    final values = recordWanted(scheduler);
    scheduler.liveConnectionWanted.addListener(() {
      if (!scheduler.liveConnectionWanted.value) {
        scheduler.liveDisconnected();
      }
    });

    setSignedInAccount(harness, null);
    async.flushMicrotasks();
    expect(values, [false]);
    async.elapse(Duration.zero);
    harness.answerFirstRound();
    setSignedInAccount(harness, const Account(id: accountId));

    expectRequestsNow(async, harness, 3);
    expect(values, [false, true]);
  });

  schedulerTest('a connection and a nudge of the last stay do not affect the '
      'next one', (async, harness) {
    final scheduler = startScheduler(async, harness);
    connect(async, harness, scheduler);
    holdNextRound(harness);
    scheduler.liveNudged();
    expectRequestsNow(async, harness, 3);
    scheduler.liveNudged();

    setSignedInAccount(harness, null);
    async.elapse(Duration.zero);
    harness.answerFirstRound();
    setSignedInAccount(harness, const Account(id: accountId));
    expectRequestsNow(async, harness, 4);
    expect(scheduler.activity.value, SyncActivity.idle);
    answerNextRounds(harness, 2);

    expectRequestsAfter(async, harness, const Duration(seconds: 60));
    scheduler.liveNudged();
    expectRequestsNow(async, harness, 6);
  });

  for (final (status, code) in [
    (410, 'account-gone'),
    (403, 'app-version-unsupported'),
  ]) {
    schedulerTest('$code ends the connection', (async, harness) {
      final scheduler = startScheduler(async, harness);
      connect(async, harness, scheduler);
      harness.server.answerProblem(status, code: code);

      scheduler.liveNudged();
      expectRequestsNow(async, harness, 3);

      expect(scheduler.liveConnectionWanted.value, isFalse);
      scheduler
        ..liveNudged()
        ..liveConnected();
      async.elapse(const Duration(hours: 1));
      expect(harness.server.requests, hasLength(3));
    });
  }

  schedulerTest('the activity is connected only while connected and idle', (
    async,
    harness,
  ) {
    final scheduler = startScheduler(async, harness);
    expect(scheduler.activity.value, SyncActivity.idle);

    final heldRound = holdNextRound(harness);
    scheduler.liveConnected();
    async.elapse(Duration.zero);
    expect(scheduler.activity.value, SyncActivity.syncing);
    heldRound.release();
    async.elapse(Duration.zero);
    expect(scheduler.activity.value, SyncActivity.connected);

    writeNoteAndWait(async, harness, 'note-a');
    expect(scheduler.activity.value, SyncActivity.backingOff);
    answerNextRounds(harness, 1);
    async.elapse(const Duration(milliseconds: 500));
    expect(scheduler.activity.value, SyncActivity.connected);

    scheduler.liveDisconnected();
    expect(scheduler.activity.value, SyncActivity.idle);
  });

  schedulerTest('disposing the scheduler ends the connection and ignores later '
      'events', (async, harness) {
    final scheduler = startScheduler(async, harness);
    final values = recordWanted(scheduler);

    harness.container.invalidate(syncSchedulerProvider);
    async.elapse(Duration.zero);
    scheduler
      ..liveConnected()
      ..liveNudged()
      ..liveDisconnected();
    async.elapse(const Duration(hours: 1));

    expect(values, [false]);
    expect(harness.server.requests, hasLength(1));
  });
}
