import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../sync_test_setup.dart';
import '../test_data_types.dart';

const writeDelay = Duration(milliseconds: 300);

void schedulerTest(
  String description,
  void Function(FakeAsync async, SyncTestHarness harness) body,
) => test(description, () {
  fakeAsync(
    (async) => body(
      async,
      settle(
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
    harness.container.read(appForegroundProvider.notifier).state = inForeground;

void writeNote(FakeAsync async, SyncTestHarness harness, String recordId) {
  settle(async, harness.create(testNote, recordId, recordId));
  async.elapse(Duration.zero);
}

void writeHeldNote(
  FakeAsync async,
  SyncTestHarness harness,
  String recordId,
  Duration hold,
) {
  settle(async, harness.create(testNote, recordId, recordId, hold: hold));
  async.elapse(Duration.zero);
}

void writeNoteAndWait(
  FakeAsync async,
  SyncTestHarness harness,
  String recordId,
) {
  writeNote(async, harness, recordId);
  async.elapse(writeDelay);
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

/// Fails rounds until the backoff lasts 15 s, longer than the holds of tests.
void failRoundsUntilLongBackoff(
  FakeAsync async,
  SyncScheduler scheduler,
  SyncTestHarness harness,
) {
  for (var failures = 0; failures < 5; failures++) {
    harness.server.answerProblem(500);
    settle(async, scheduler.syncNow());
  }
}

void failNextRoundWithServerWait(SyncTestHarness harness, int seconds) =>
    harness.server.answerProblem(
      429,
      code: 'rate-limited',
      headers: {
        'retry-after': ['$seconds'],
      },
    );

T settle<T>(FakeAsync async, Future<T> future) {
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
