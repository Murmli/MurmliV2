import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/account_statuses.dart';
import 'sync_test_setup.dart';
import 'test_data_types.dart';

void main() {
  late SyncTestHarness harness;

  setUp(() async {
    harness = await SyncTestHarness.start();
  });

  Future<List<int>> commandTimes() async => [
    for (final command in await harness.readCommands()) command.time,
  ];

  test(
    'write before the first completed round throws SyncNotReadyException',
    () async {
      harness.server.answerProblem(500);
      await harness.core.runRound();

      await expectLater(
        harness.create(testNote, 'note-a', 'a'),
        throwsA(isA<SyncNotReadyException>()),
      );
      expect(await harness.readCommands(), isEmpty);
    },
  );

  test('watchFirstSyncCompleted is false until the first completed round and '
      'again after signing out', () async {
    final readiness = expectLater(
      harness.core.watchFirstSyncCompleted(),
      emitsInOrder([false, true]),
    );

    await harness.completeFirstRound();
    await readiness;
    await harness.core.adoptAccount(null);

    expect(await harness.core.watchFirstSyncCompleted().first, isFalse);
  });

  test('personalScopeId after the first completed round is the id of the '
      'personal scope', () async {
    await harness.completeFirstRound();

    expect(
      await harness.core.write(
        (transaction) async => transaction.personalScopeId,
      ),
      personalScopeId,
    );
  });

  test('personalScopeId after a first round without the personal scope throws '
      'SyncNotReadyException', () async {
    harness.server.answer(
      (_) => harness.response(token: firstToken, coversAllScopes: true),
    );
    await harness.core.runRound();

    await expectLater(
      harness.core.write((transaction) async => transaction.personalScopeId),
      throwsA(isA<SyncNotReadyException>()),
    );
  });

  group('write after the first completed round', () {
    setUp(() async {
      await harness.completeFirstRound(
        records: [serverRecord(testNote, 'server-note', 'original')],
      );
    });

    test('with an action that throws midway stores neither data nor '
        'command', () async {
      await expectLater(
        harness.core.write((transaction) async {
          await transaction.create(
            dataType: testNote,
            scopeId: personalScopeId,
            recordId: 'note-a',
            fields: {'text': 'a'},
          );
          throw StateError('action failed');
        }),
        throwsStateError,
      );

      expect(await harness.readCommands(), isEmpty);
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'original',
      });
    });

    test('with a later change over a limit stores neither the earlier change '
        'nor any command', () async {
      await expectLater(
        harness.core.write((transaction) async {
          await transaction.setFields(
            dataType: testNote,
            scopeId: personalScopeId,
            recordId: 'server-note',
            fields: {'text': 'changed'},
          );
          await transaction.create(
            dataType: testNote,
            scopeId: personalScopeId,
            recordId: 'note-a',
            fields: {'text': 'x' * (testNoteMaxTextLength + 1)},
          );
        }),
        throwsA(isA<SyncLimitExceededException>()),
      );

      expect(await harness.readCommands(), isEmpty);
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'original',
      });
    });

    test('with a value over a limit creates no command', () async {
      await expectLater(
        harness.setField(
          testNote,
          'server-note',
          'x' * (testNoteMaxTextLength + 1),
        ),
        throwsA(isA<SyncLimitExceededException>()),
      );

      expect(await harness.readCommands(), isEmpty);
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'original',
      });
    });

    test('after a small backward clock jump keeps the time of the previous '
        'command and after a large one follows the clock', () async {
      final start = harness.now;

      await harness.create(testNote, 'note-a', 'a');
      harness.now = start.subtract(const Duration(minutes: 2));
      await harness.create(testNote, 'note-b', 'b');
      harness.now = start.subtract(const Duration(minutes: 10));
      await harness.create(testNote, 'note-c', 'c');

      expect(await commandTimes(), [
        start.millisecondsSinceEpoch,
        start.millisecondsSinceEpoch,
        start.subtract(const Duration(minutes: 10)).millisecondsSinceEpoch,
      ]);
    });

    test('corrects command times by the clock offset to the server', () async {
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          serverTime: harness.now.add(const Duration(seconds: 30)),
        ),
      );
      await harness.core.runRound();

      await harness.create(testNote, 'note-a', 'a');

      expect(await commandTimes(), [
        harness.now.add(const Duration(seconds: 30)).millisecondsSinceEpoch,
      ]);
    });

    test('notifies commandsQueued with the hold of the write', () async {
      final queued = expectLater(
        harness.core.commandsQueued,
        emitsInOrder([null, const Duration(seconds: 2)]),
      );

      await harness.create(testNote, 'note-a', 'a');
      await harness.create(
        testNote,
        'note-b',
        'b',
        hold: const Duration(seconds: 2),
      );

      await queued;
    });

    test(
      'counts its command as pending until the server confirmed it',
      () async {
        await harness.create(testNote, 'note-a', 'a');
        await harness.create(testNote, 'note-b', 'b');
        final pendingCountBeforeRound = await harness.core
            .pendingCommandCount();
        harness.answerApplyingAll(token: 'second-token');

        await harness.core.runRound();

        expect(pendingCountBeforeRound, 2);
        expect(await harness.core.pendingCommandCount(), 0);
      },
    );
  });

  group('write without the right to write', () {
    setUp(() async {
      harness = await SyncTestHarness.start(
        dataTypes: const [...testDataTypes, AccountStatusDataType()],
      );
    });

    Future<void> completeFirstRound({AccountStatus? status}) =>
        harness.completeFirstRound(
          records: [
            serverRecord(testNote, 'server-note', 'original'),
            if (status != null) accountStatusRecord(status),
          ],
          scopes: [
            scopeBlock(
              'board',
              kind: 'testBoard',
              fullState: true,
              records: [
                serverRecord(testBoard, 'board', 'Board'),
                serverRecord(testCard, 'card', 'Card'),
              ],
            ),
          ],
        );

    Future<void> receiveStatus(AccountStatus status) async {
      harness.server.answer(
        (_) => harness.response(
          token: 'status-token',
          scopes: [
            scopeBlock(personalScopeId, records: [accountStatusRecord(status)]),
          ],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);
    }

    final forbiddenWrites = <String, Future<void> Function()>{
      'create of a record': () => harness.create(testNote, 'note-a', 'a'),
      'change of a record': () =>
          harness.setField(testNote, 'server-note', 'changed'),
      'delete of a record': () => harness.delete(testNote, 'server-note'),
      'create of a root record': () =>
          harness.create(testBoard, 'board-b', 'B', scopeId: 'board-b'),
      'change of a root record': () =>
          harness.setField(testBoard, 'board', 'changed', scopeId: 'board'),
      'delete of a record in a shared scope': () =>
          harness.delete(testCard, 'card', scopeId: 'board'),
    };
    for (final MapEntry(key: description, value: forbiddenWrite)
        in forbiddenWrites.entries) {
      test('throws for the $description and changes nothing', () async {
        await completeFirstRound(status: readOnlyStatus);
        final before = await harness.snapshot();

        await expectLater(
          forbiddenWrite(),
          throwsA(isA<AccountMayNotWriteException>()),
        );

        expect(await harness.snapshot(), before);
      });
    }

    test('keeps no command of an action with several', () async {
      await completeFirstRound(status: readOnlyStatus);
      final before = await harness.snapshot();

      await expectLater(
        harness.core.write((transaction) async {
          await transaction.delete(
            dataType: testBoard,
            scopeId: 'board',
            recordId: 'board',
          );
          await transaction.setFields(
            dataType: testNote,
            scopeId: personalScopeId,
            recordId: 'server-note',
            fields: {testNote.field: 'changed'},
          );
        }),
        throwsA(isA<AccountMayNotWriteException>()),
      );

      expect(await harness.snapshot(), before);
    });

    test('queues the delete of a root record as the only command', () async {
      await completeFirstRound(status: readOnlyStatus);

      await harness.delete(testBoard, 'board', scopeId: 'board');

      final command = (await harness.readCommands()).single;
      expect((command.kind, command.recordId), ('delete', 'board'));
      expect(await testBoard.readRecords(harness.database), isEmpty);
    });

    test('still runs an action that queues nothing and tells it the '
        'right', () async {
      await completeFirstRound(status: readOnlyStatus);

      expect(
        await harness.core.write((transaction) async => transaction.mayWrite),
        isFalse,
      );
    });

    test('does not apply while the status is unknown', () async {
      await completeFirstRound();

      expect(
        await harness.core.write((transaction) async => transaction.mayWrite),
        isTrue,
      );
      await harness.setField(testNote, 'server-note', 'changed');

      expect(await harness.readCommands(), hasLength(1));
    });

    test('ends with the round that brings the right back', () async {
      await completeFirstRound(status: readOnlyStatus);
      await expectLater(
        harness.setField(testNote, 'server-note', 'changed'),
        throwsA(isA<AccountMayNotWriteException>()),
      );

      await receiveStatus(creditsStatus);
      await harness.setField(testNote, 'server-note', 'changed');

      expect(await harness.readCommands(), hasLength(1));
    });

    test('still withdraws a command held since before', () async {
      await completeFirstRound(status: creditsStatus);
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'changed',
        hold: const Duration(seconds: 2),
      );
      await receiveStatus(readOnlyStatus);

      final withdrawn = await harness.core.withdraw(
        [commandId],
        (restore) => restore.restoreRecord(
          dataType: testNote,
          scopeId: personalScopeId,
          recordId: 'server-note',
          fields: {testNote.field: 'original'},
        ),
      );

      expect(withdrawn, isTrue);
      expect(await harness.readCommands(), isEmpty);
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'original',
      });
    });
  });

  group('held write', () {
    const hold = Duration(seconds: 2);

    setUp(() async {
      await harness.completeFirstRound(
        records: [serverRecord(testNote, 'server-note', 'original')],
      );
    });

    Future<List<String>> runRoundSendingCommands() async {
      harness.answerApplyingAll(token: 'next-token');
      await harness.core.runRound();
      return sentCommandIds(harness.server.requestBodies.last);
    }

    Future<bool> withdrawRestoringOriginal(String commandId) =>
        harness.core.withdraw(
          [commandId],
          (restore) => restore.restoreRecord(
            dataType: testNote,
            scopeId: personalScopeId,
            recordId: 'server-note',
            fields: {testNote.field: 'original'},
          ),
        );

    test('is left out of rounds before the end of its hold and sent by the '
        'first round after it', () async {
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );

      final sentDuringHold = await runRoundSendingCommands();
      final pendingDuringHold =
          harness.server.requestBodies.last['pendingCommandCount'];
      harness.now = harness.now.add(hold);
      final sentAfterHold = await runRoundSendingCommands();

      expect(sentDuringHold, isEmpty);
      expect(pendingDuringHold, 1);
      expect(sentAfterHold, [commandId]);
    });

    test('moves the end of the hold for every held command', () async {
      final first = await harness.setField(
        testNote,
        'server-note',
        'first',
        hold: hold,
      );
      harness.now = harness.now.add(const Duration(milliseconds: 1500));
      final second = await harness.create(testNote, 'note-a', 'a', hold: hold);

      harness.now = harness.now.add(const Duration(milliseconds: 1000));
      final sentAfterFirstHold = await runRoundSendingCommands();
      harness.now = harness.now.add(const Duration(milliseconds: 1000));
      final sentAfterSecondHold = await runRoundSendingCommands();

      expect(sentAfterFirstHold, isEmpty);
      expect(sentAfterSecondHold, [first, second]);
    });

    test('keeps only its own hold after a longer hold was withdrawn', () async {
      final withdrawnCommandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: const Duration(seconds: 11),
      );
      expect(await withdrawRestoringOriginal(withdrawnCommandId), isTrue);

      await harness.setField(testNote, 'server-note', 'again', hold: hold);

      expect(harness.core.heldCommandsRemaining(), hold);
    });

    test('keeps only its own hold when the clock jumped back after an earlier '
        'hold was sent', () async {
      final sentCommandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );
      harness.now = harness.now.add(hold);
      expect(await runRoundSendingCommands(), [sentCommandId]);
      harness.now = harness.now.subtract(const Duration(hours: 3));

      await harness.setField(testNote, 'server-note', 'again', hold: hold);

      expect(harness.core.heldCommandsRemaining(), hold);
    });

    test('extendHold moves the end of every held command', () async {
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );
      harness.now = harness.now.add(const Duration(milliseconds: 1500));
      harness.core.extendHold(hold);

      harness.now = harness.now.add(const Duration(milliseconds: 1000));
      final sentAfterFirstHold = await runRoundSendingCommands();
      harness.now = harness.now.add(const Duration(milliseconds: 1000));
      final sentAfterExtendedHold = await runRoundSendingCommands();

      expect(sentAfterFirstHold, isEmpty);
      expect(sentAfterExtendedHold, [commandId]);
    });

    test('extendHold without held commands does not delay a later held '
        'write', () async {
      harness.core.extendHold(const Duration(seconds: 10));
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );

      harness.now = harness.now.add(hold);

      expect(await runRoundSendingCommands(), [commandId]);
    });

    test('is sent by the next round once released', () async {
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );

      final released = harness.core.releaseHeldCommands();

      expect(released, isTrue);
      expect(await runRoundSendingCommands(), [commandId]);
    });

    test('keeps later commands of its record waiting behind it but not other '
        'records', () async {
      await harness.setField(testNote, 'server-note', 'held', hold: hold);
      await harness.setField(testNote, 'server-note', 'unheld');
      final otherRecord = await harness.create(testNote, 'note-a', 'a');

      expect(await runRoundSendingCommands(), [otherRecord]);
    });

    test('does not make a round run again immediately', () async {
      await harness.setField(testNote, 'server-note', 'held', hold: hold);
      await harness.create(testNote, 'note-a', 'a');
      harness.answerApplyingAll(token: 'next-token');

      expect(await harness.core.runRound(), roundOutcome);
      expect(await harness.readCommands(), hasLength(1));
    });

    test('withdrawn before any request removes the command and restores the '
        'local values, so the server never receives it', () async {
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );

      final withdrawn = await withdrawRestoringOriginal(commandId);
      harness.now = harness.now.add(hold);
      final sentAfterHold = await runRoundSendingCommands();

      expect(withdrawn, isTrue);
      expect(await harness.readCommands(), isEmpty);
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'original',
      });
      expect(sentAfterHold, isEmpty);
    });

    test('cannot be withdrawn while a request carries it', () async {
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );
      harness.core.releaseHeldCommands();
      final response = harness.server.answerAfterRelease(
        (_) => harness.response(
          token: 'next-token',
          results: [commandResult(commandId, 'applied')],
        ),
      );
      final round = harness.core.runRound();
      await response.arrived;

      final withdrawn = await withdrawRestoringOriginal(commandId);
      response.release();
      await round;

      expect(withdrawn, isFalse);
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'checked',
      });
    });

    test('cannot be withdrawn after a request carried it, even while it stays '
        'queued', () async {
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );
      harness.now = harness.now.add(hold);
      harness.server.answer(
        (_) => harness.response(
          token: 'next-token',
          results: [commandResult(commandId, 'accepted')],
        ),
      );
      await harness.core.runRound();

      final withdrawn = await withdrawRestoringOriginal(commandId);

      expect(withdrawn, isFalse);
      expect(
        [for (final command in await harness.readCommands()) command.id],
        [commandId],
      );
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'checked',
      });
    });

    test(
      'cannot be withdrawn once a later command targets its record',
      () async {
        final commandId = await harness.setField(
          testNote,
          'server-note',
          'checked',
          hold: hold,
        );
        await harness.setField(testNote, 'server-note', 'edited');

        final withdrawn = await withdrawRestoringOriginal(commandId);

        expect(withdrawn, isFalse);
        expect(await harness.readCommands(), hasLength(2));
        expect(await testNote.readRecords(harness.database), {
          'server-note': 'edited',
        });
      },
    );

    test('several cannot be withdrawn once a later command targets the record '
        'of one of them', () async {
      final otherCommandId = await harness.setField(
        testNote,
        'other-note',
        'checked',
        hold: hold,
      );
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );
      final laterCommandId = await harness.setField(
        testNote,
        'server-note',
        'edited',
      );

      final withdrawn = await harness.core.withdraw([
        otherCommandId,
        commandId,
      ], (_) async => fail('must not restore'));

      expect(withdrawn, isFalse);
      expect(
        [for (final command in await harness.readCommands()) command.id],
        [otherCommandId, commandId, laterCommandId],
      );
    });

    test('cannot be withdrawn after a full state without its record', () async {
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'checked',
        hold: hold,
      );
      harness.server.answer(
        (_) => harness.response(
          token: 'next-token',
          scopes: [scopeBlock(personalScopeId, fullState: true)],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);

      final withdrawn = await withdrawRestoringOriginal(commandId);

      expect(withdrawn, isFalse);
      expect(
        [for (final command in await harness.readCommands()) command.id],
        [commandId],
      );
      expect(await testNote.readRecords(harness.database), isEmpty);
    });

    test('that deletes, withdrawn after another device changed the record, '
        'keeps an earlier own change that is still queued', () async {
      final ownChange = await harness.setField(testNote, 'server-note', 'own');
      harness.server.answer(
        (_) => harness.response(
          token: 'next-token',
          results: [commandResult(ownChange, 'accepted')],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);
      final deletion = await harness.core.write(
        (transaction) => transaction.delete(
          dataType: testNote,
          scopeId: personalScopeId,
          recordId: 'server-note',
        ),
        hold: hold,
      );
      harness.server.answer(
        (_) => harness.response(
          token: 'later-token',
          results: [commandResult(ownChange, 'accepted')],
          scopes: [
            scopeBlock(
              personalScopeId,
              records: [serverRecord(testNote, 'server-note', 'foreign')],
            ),
          ],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);

      final withdrawn = await withdrawRestoringOriginal(deletion);

      expect(withdrawn, isTrue);
      expect(
        [for (final command in await harness.readCommands()) command.id],
        [ownChange],
      );
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'own',
      });
    });

    test('can be withdrawn although another device changed the record during '
        'an earlier hold', () async {
      await harness.setField(testNote, 'server-note', 'first', hold: hold);
      harness.server.answer(
        (_) => harness.response(
          token: 'foreign-token',
          scopes: [
            scopeBlock(
              personalScopeId,
              records: [serverRecord(testNote, 'server-note', 'foreign')],
            ),
          ],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);
      harness.now = harness.now.add(hold);
      await runRoundSendingCommands();
      final commandId = await harness.setField(
        testNote,
        'server-note',
        'second',
        hold: hold,
      );

      final withdrawn = await withdrawRestoringOriginal(commandId);

      expect(withdrawn, isTrue);
      expect(await harness.readCommands(), isEmpty);
      expect(await testNote.readRecords(harness.database), {
        'server-note': 'original',
      });
    });
  });
}
