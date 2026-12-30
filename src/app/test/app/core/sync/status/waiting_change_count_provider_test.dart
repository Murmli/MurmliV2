import 'package:app/app/core/sync/status/waiting_change_count_provider.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../live/sync_scheduler_test_setup.dart';
import '../sync_test_setup.dart';
import '../test_data_types.dart';

void main() {
  const hold = Duration(seconds: 2);

  SyncScheduler startCounting(FakeAsync async, SyncTestHarness harness) {
    final scheduler = startScheduler(async, harness);
    harness.container.listen(waitingChangeCountProvider, (_, _) {});
    async.elapse(Duration.zero);
    return scheduler;
  }

  int count(SyncTestHarness harness) =>
      harness.container.read(waitingChangeCountProvider).requireValue;

  schedulerTest('waitingChangeCount counts changed records until the server '
      'has applied their commands', (async, harness) {
    startCounting(async, harness);
    expect(count(harness), 0);

    writeNote(async, harness, 'note-a');
    writeNote(async, harness, 'note-b');
    expect(count(harness), 2);

    harness.answerApplyingAll(token: 'second-token');
    async.elapse(writeDelay);
    expect(count(harness), 0);
  });

  schedulerTest('waitingChangeCount counts several commands of one record '
      'once', (async, harness) {
    startCounting(async, harness);
    writeNote(async, harness, 'note-a');
    settle(async, harness.setField(testNote, 'note-a', 'changed'));
    async.elapse(Duration.zero);

    expect(settle(async, harness.readCommands()), hasLength(2));
    expect(count(harness), 1);
  });

  schedulerTest('waitingChangeCount counts records of different data types '
      'with the same id separately', (async, harness) {
    startCounting(async, harness);
    writeNote(async, harness, 'shared-id');
    settle(async, harness.create(testCard, 'shared-id', 'card'));
    async.elapse(Duration.zero);

    expect(count(harness), 2);
  });

  schedulerTest('waitingChangeCount leaves held commands out until their hold '
      'has ended', (async, harness) {
    startCounting(async, harness);
    writeHeldNote(async, harness, 'note-a', hold);
    final heldRound = harness.server.answerAfterRelease(
      (_) => harness.response(token: 'second-token'),
    );

    async.elapse(hold - const Duration(milliseconds: 1));
    expect(count(harness), 0);

    async.elapse(const Duration(milliseconds: 1));
    expect(count(harness), 1);
    heldRound.release();
    async.elapse(Duration.zero);
  });

  schedulerTest('waitingChangeCount counts held commands at the end of their '
      'hold during a backoff without a request', (async, harness) {
    final scheduler = startCounting(async, harness);
    failRoundsUntilLongBackoff(async, scheduler, harness);
    final requestCount = harness.server.requests.length;
    writeHeldNote(async, harness, 'note-a', hold);

    async.elapse(hold - const Duration(milliseconds: 1));
    expect(count(harness), 0);

    async.elapse(const Duration(milliseconds: 1));
    expect(count(harness), 1);
    expect(harness.server.requests, hasLength(requestCount));
  });

  schedulerTest('waitingChangeCount counts other changes during a hold', (
    async,
    harness,
  ) {
    startCounting(async, harness);
    writeHeldNote(async, harness, 'note-a', hold);
    writeNote(async, harness, 'note-b');

    expect(count(harness), 1);
  });
}
