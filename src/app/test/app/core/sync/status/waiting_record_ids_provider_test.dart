import 'dart:async';

import 'package:app/app/core/sync/status/waiting_change_count_provider.dart';
import 'package:app/app/core/sync/status/waiting_record_ids_provider.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../live/sync_scheduler_test_setup.dart';
import '../sync_test_setup.dart';
import '../test_data_types.dart';

void main() {
  const hold = Duration(seconds: 2);
  const oneMillisecond = Duration(milliseconds: 1);
  final waitingNoteIds = waitingRecordIdsProvider(
    scopeId: personalScopeId,
    dataType: testNote.name,
  );

  SyncScheduler startWatching(FakeAsync async, SyncTestHarness harness) {
    final scheduler = startScheduler(async, harness);
    harness.container
      ..listen(waitingNoteIds, (_, _) {})
      ..listen(waitingChangeCountProvider, (_, _) {});
    async.elapse(Duration.zero);
    return scheduler;
  }

  void expectWaiting(SyncTestHarness harness, Set<String> recordIds) {
    expect(harness.container.read(waitingNoteIds).requireValue, recordIds);
    expect(
      harness.container.read(waitingChangeCountProvider).requireValue,
      recordIds.length,
    );
  }

  void writeSyncedNote(
    FakeAsync async,
    SyncTestHarness harness,
    String recordId,
  ) {
    harness.answerApplyingAll(token: 'token-with-$recordId');
    writeNoteAndWait(async, harness, recordId);
    expectWaiting(harness, {});
  }

  void changeHeld(FakeAsync async, SyncTestHarness harness, String recordId) {
    settle(async, harness.setField(testNote, recordId, 'checked', hold: hold));
  }

  schedulerTest('waitingRecordIds contains a new record until the server has '
      'applied its command', (async, harness) {
    startWatching(async, harness);
    expectWaiting(harness, {});

    writeNote(async, harness, 'note-a');
    expectWaiting(harness, {'note-a'});

    harness.answerApplyingAll(token: 'second-token');
    async.elapse(writeDelay);
    expectWaiting(harness, {});
  });

  schedulerTest('waitingRecordIds contains a synced record with a held change '
      'only after the hold', (async, harness) {
    startWatching(async, harness);
    writeSyncedNote(async, harness, 'note-a');
    changeHeld(async, harness, 'note-a');
    final heldRound = harness.server.answerAfterRelease(
      (_) => harness.response(token: 'last-token'),
    );

    async.elapse(hold - oneMillisecond);
    expectWaiting(harness, {});

    async.elapse(oneMillisecond);
    expectWaiting(harness, {'note-a'});
    heldRound.release();
    async.elapse(Duration.zero);
  });

  schedulerTest('waitingRecordIds during a backoff contains a held change '
      'exactly from the end of its extended hold without a request', (
    async,
    harness,
  ) {
    final scheduler = startWatching(async, harness);
    writeSyncedNote(async, harness, 'note-a');
    failRoundsUntilLongBackoff(async, scheduler, harness);
    final requestCount = harness.server.requests.length;
    changeHeld(async, harness, 'note-a');

    async.elapse(const Duration(seconds: 1));
    harness.core.extendHold(hold);
    async.elapse(hold - oneMillisecond);
    expectWaiting(harness, {});

    async.elapse(oneMillisecond);
    expectWaiting(harness, {'note-a'});
    expect(harness.server.requests, hasLength(requestCount));
  });

  schedulerTest('waitingRecordIds contains a held change at once when its hold '
      'ends early', (async, harness) {
    startWatching(async, harness);
    writeSyncedNote(async, harness, 'note-a');
    changeHeld(async, harness, 'note-a');
    expectWaiting(harness, {});
    final heldRound = harness.server.answerAfterRelease(
      (_) => harness.response(token: 'last-token'),
    );

    setForeground(harness, false);
    async.elapse(Duration.zero);

    expectWaiting(harness, {'note-a'});
    heldRound.release();
    async.elapse(Duration.zero);
  });

  schedulerTest('waitingRecordIds contains a record never sent while a later '
      'change of it is held', (async, harness) {
    startWatching(async, harness);
    writeNote(async, harness, 'note-a');
    changeHeld(async, harness, 'note-a');

    expectWaiting(harness, {'note-a'});
  });

  schedulerTest('waitingRecordIds leaves out other scopes and the root record '
      'of its scope', (async, harness) {
    startScheduler(
      async,
      harness,
      scopes: [
        for (final boardId in ['board-a', 'board-b'])
          scopeBlock(
            boardId,
            kind: 'testBoard',
            fullState: true,
            records: [serverRecord(testBoard, boardId, 'title')],
          ),
      ],
    );
    final waitingCardIds = waitingRecordIdsProvider(
      scopeId: 'board-a',
      dataType: testCard.name,
    );
    harness.container.listen(waitingCardIds, (_, _) {});
    settle(
      async,
      harness.setField(testBoard, 'board-a', 'renamed', scopeId: 'board-a'),
    );
    for (final (cardId, boardId) in [
      ('card-a', 'board-a'),
      ('card-b', 'board-b'),
    ]) {
      settle(async, harness.create(testCard, cardId, 'card', scopeId: boardId));
    }

    expect(harness.container.read(waitingCardIds).requireValue, {'card-a'});
  });

  schedulerTest('watchWaitingRecordIds emits nothing for a queue change that '
      'keeps the same records', (async, harness) {
    startScheduler(async, harness);
    final emissions = <Set<String>>[];
    final subscription = harness.core
        .watchWaitingRecordIds(
          scopeId: personalScopeId,
          dataType: testNote.name,
        )
        .listen(emissions.add);
    addTearDown(subscription.cancel);
    async.elapse(Duration.zero);
    writeNote(async, harness, 'note-a');

    settle(async, harness.setField(testNote, 'note-a', 'changed'));
    settle(async, harness.create(testCard, 'card-a', 'card'));

    expect(emissions, [
      <String>{},
      {'note-a'},
    ]);
  });

  schedulerTest('watchWaitingRecordIds leaves no timer behind when its '
      'subscription is cancelled during a hold', (async, harness) {
    settle(async, harness.completeFirstRound());
    final subscription = harness.core
        .watchWaitingRecordIds(
          scopeId: personalScopeId,
          dataType: testNote.name,
        )
        .listen((_) {});
    writeHeldNote(async, harness, 'note-a', hold);
    expect(async.pendingTimers, hasLength(1));

    unawaited(subscription.cancel());
    async.elapse(Duration.zero);

    expect(async.pendingTimers, isEmpty);
  });
}
