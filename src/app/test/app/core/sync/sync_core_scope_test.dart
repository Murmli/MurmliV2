import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_notice.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_test_setup.dart';
import 'test_data_types.dart';

const _boardId = 'board-scope';

Map<String, Object?> _rejection(
  String commandId, {
  String reason = 'accountMayNotWrite',
}) => commandResult(commandId, 'rejected', reason: reason);

Map<String, Object?> _repeatedRejection(String commandId) => {
  'commandId': commandId,
  'status': 'alreadyProcessed',
  'original': {'status': 'rejected', 'reason': 'accountMayNotWrite'},
};

void main() {
  late SyncTestHarness harness;

  setUp(() async {
    harness = await SyncTestHarness.start();
  });

  Map<String, Object?> boardBlock({bool fullState = true}) => scopeBlock(
    _boardId,
    kind: 'testBoard',
    fullState: fullState,
    records: [
      serverRecord(testBoard, _boardId, 'Groceries'),
      serverRecord(testCard, 'card-1', 'Milk'),
      serverRecord(testCard, 'card-2', 'Bread'),
    ],
    members: [
      serverMember('own-member', name: 'Me', isOwn: true),
      serverMember('other-member', name: 'Other'),
    ],
  );

  Future<List<String>> memberIdsOfBoard() async => [
    for (final member in await harness.core.watchMembers(_boardId).first)
      member.memberId,
  ];

  test('runRound with a full state replaces the records of the scope and keeps '
      'the effects of queued commands', () async {
    await harness.completeFirstRound(
      records: [
        serverRecord(testNote, 'note-1', 'one'),
        serverRecord(testNote, 'note-2', 'two'),
      ],
    );
    await harness.setField(testNote, 'note-1', 'edited locally');
    await harness.create(testNote, 'local-note', 'local');
    harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        scopes: [
          scopeBlock(
            personalScopeId,
            fullState: true,
            records: [
              serverRecord(testNote, 'note-1', 'changed on server'),
              serverRecord(testNote, 'note-3', 'three'),
            ],
          ),
        ],
      ),
    );

    await harness.core.runRound();

    expect(await testNote.readRecords(harness.database), {
      'note-1': 'edited locally',
      'note-3': 'three',
      'local-note': 'local',
    });
    expect(await harness.readCommands(), hasLength(2));
  });

  test('runRound applies a deleted record only to the record of that id in its '
      'scope', () async {
    await harness.completeFirstRound(
      records: [serverRecord(testCard, 'card-1', 'Personal card')],
      scopes: [scopeBlock(_boardId, kind: 'testBoard', fullState: true)],
    );
    harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        scopes: [
          scopeBlock(
            _boardId,
            kind: 'testBoard',
            deletedRecords: [
              {'dataType': 'testCard', 'id': 'card-1'},
            ],
          ),
        ],
      ),
    );

    await harness.core.runRound();

    expect(await testCard.readRecords(harness.database), {
      'card-1': 'Personal card',
    });
  });

  test('runRound with a response covering all scopes removes every other local '
      'scope', () async {
    await harness.completeFirstRound(scopes: [boardBlock()]);
    harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        coversAllScopes: true,
        scopes: [scopeBlock(personalScopeId)],
      ),
    );

    await harness.core.runRound();

    expect(await harness.readScopeIds(), [personalScopeId]);
    expect(await testBoard.readRecords(harness.database), isEmpty);
    expect(await testCard.readRecords(harness.database), isEmpty);
    expect(await memberIdsOfBoard(), isEmpty);
  });

  test(
    'runRound stores an offer of the ownership to a member and drops it once '
    'the server no longer names it',
    () async {
      Map<String, Object?> blockWithOffer({required bool ownershipOffered}) =>
          scopeBlock(
            _boardId,
            kind: 'testBoard',
            members: [
              serverMember('own-member', isOwn: true),
              serverMember('other-member', ownershipOffered: ownershipOffered),
            ],
          );
      Future<List<String>> offeredMemberIds() async => [
        for (final member in await harness.core.watchMembers(_boardId).first)
          if (member.ownershipOffered) member.memberId,
      ];
      await harness.completeFirstRound(scopes: [boardBlock()]);
      harness.server
        ..answer(
          (_) => harness.response(
            token: 'second-token',
            scopes: [blockWithOffer(ownershipOffered: true)],
          ),
        )
        ..answer(
          (_) => harness.response(
            token: 'third-token',
            scopes: [blockWithOffer(ownershipOffered: false)],
          ),
        );

      await harness.core.runRound();
      expect(await offeredMemberIds(), ['other-member']);

      await harness.core.runRound();
      expect(await offeredMemberIds(), isEmpty);
    },
  );

  group('runRound with a removed scope', () {
    setUp(() async {
      await harness.completeFirstRound(scopes: [boardBlock()]);
      await harness.setField(testCard, 'card-1', 'Oat milk', scopeId: _boardId);
      await harness.create(testNote, 'note-a', 'a');
    });

    void answerRemovedBoard({
      required bool removedByOwnAccount,
      bool coversAllScopes = false,
      List<Object?> results = const [],
    }) => harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        results: results,
        coversAllScopes: coversAllScopes,
        scopes: [
          if (coversAllScopes) scopeBlock(personalScopeId, fullState: true),
        ],
        removedScopes: [
          {'scopeId': _boardId, 'removedByOwnAccount': removedByOwnAccount},
        ],
      ),
    );

    test('removes it with its queued commands and leaves a notice with its '
        'label', () async {
      answerRemovedBoard(removedByOwnAccount: false);

      await harness.core.runRound();

      expect(await harness.readScopeIds(), [personalScopeId]);
      expect(await testBoard.readRecords(harness.database), isEmpty);
      expect(await testCard.readRecords(harness.database), isEmpty);
      expect(await memberIdsOfBoard(), isEmpty);
      expect(
        [for (final command in await harness.readCommands()) command.recordId],
        ['note-a'],
      );
      final [notice] = await harness.core.watchNotices().first;
      expect(
        (notice.kind, notice.scopeId, notice.label),
        (SyncNoticeKind.removedScope, _boardId, 'Groceries'),
      );
    });

    test('leaves a notice with its label when the response covers all '
        'scopes', () async {
      answerRemovedBoard(removedByOwnAccount: false, coversAllScopes: true);

      await harness.core.runRound();

      final [notice] = await harness.core.watchNotices().first;
      expect(
        (notice.kind, notice.scopeId, notice.label),
        (SyncNoticeKind.removedScope, _boardId, 'Groceries'),
      );
    });

    test('leaves only the notice of the removal when the same response rejects '
        'a command of it', () async {
      final commandOfBoard = (await harness.readCommands()).singleWhere(
        (command) => command.scopeId == _boardId,
      );
      answerRemovedBoard(
        removedByOwnAccount: false,
        results: [
          commandResult(commandOfBoard.id, 'rejected', reason: 'noAccess'),
        ],
      );

      await harness.core.runRound();

      expect(
        [
          for (final notice in await harness.core.watchNotices().first)
            (notice.kind, notice.scopeId),
        ],
        [(SyncNoticeKind.removedScope, _boardId)],
      );
    });

    test('leaves the notice of the removal when the same response rejects a '
        'change of its root because the account may not write', () async {
      await harness.setField(testBoard, _boardId, 'Party', scopeId: _boardId);
      answerRemovedBoard(
        removedByOwnAccount: false,
        results: [
          for (final command in await harness.readCommands())
            command.scopeId == _boardId
                ? _rejection(command.id)
                : commandResult(command.id, 'applied'),
        ],
      );

      await harness.core.runRound();

      expect(
        [
          for (final notice in await harness.core.watchNotices().first)
            (notice.kind, notice.scopeId),
        ],
        [(SyncNoticeKind.removedScope, _boardId)],
      );
      expect(harness.core.wasRemovedByOwnAccount(_boardId), isFalse);
    });

    test('dismissRemovedScopeNotice removes only the removal notice of its '
        'scope', () async {
      answerRemovedBoard(removedByOwnAccount: false);
      await harness.core.runRound();
      final database = harness.database;
      Future<void> insertNotice(SyncNoticeKind kind, String scopeId) => database
          .into(database.syncNotices)
          .insert(
            SyncNoticesCompanion.insert(
              kind: kind.name,
              scopeId: scopeId,
              createdAt: 0,
            ),
          );
      await insertNotice(SyncNoticeKind.rejectedCommand, _boardId);
      await insertNotice(SyncNoticeKind.removedScope, 'other-board');

      await harness.core.dismissRemovedScopeNotice(_boardId);

      expect(
        [
          for (final notice in await harness.core.watchNotices().first)
            (notice.kind, notice.scopeId),
        ],
        [
          (SyncNoticeKind.rejectedCommand, _boardId),
          (SyncNoticeKind.removedScope, 'other-board'),
        ],
      );
    });

    test('removed by the own account leaves no notice', () async {
      answerRemovedBoard(removedByOwnAccount: true);

      await harness.core.runRound();

      expect(await harness.readScopeIds(), [personalScopeId]);
      expect(await testCard.readRecords(harness.database), isEmpty);
      expect(await harness.core.watchNotices().first, isEmpty);
    });

    test('knows the removal by the own account by the time the scope '
        'disappears', () async {
      answerRemovedBoard(removedByOwnAccount: true);
      final knownAtDisappearance = <bool>[];
      final subscription = harness.database
          .select(harness.database.syncScopes)
          .watch()
          .listen((scopes) {
            if (!scopes.any((scope) => scope.scopeId == _boardId)) {
              knownAtDisappearance.add(
                harness.core.wasRemovedByOwnAccount(_boardId),
              );
            }
          });
      addTearDown(subscription.cancel);
      await pumpEventQueue();
      expect(harness.core.wasRemovedByOwnAccount(_boardId), isFalse);

      await harness.core.runRound();
      await pumpEventQueue();

      expect(knownAtDisappearance, [true]);
    });

    test('forgets the removal by the own account once the scope returns, so a '
        'later removal by others counts', () async {
      answerRemovedBoard(removedByOwnAccount: true);
      await harness.core.runRound();
      harness.server.answer(
        (_) => harness.response(token: 'third-token', scopes: [boardBlock()]),
      );
      await harness.core.runRound();
      expect(harness.core.wasRemovedByOwnAccount(_boardId), isFalse);

      answerRemovedBoard(removedByOwnAccount: false);
      await harness.core.runRound();

      expect(harness.core.wasRemovedByOwnAccount(_boardId), isFalse);
      expect(await harness.core.watchNotices().first, hasLength(1));
    });

    test('a removal by others counts also when the return of the scope was '
        'never seen', () async {
      answerRemovedBoard(removedByOwnAccount: true);
      await harness.core.runRound();

      answerRemovedBoard(removedByOwnAccount: false);
      await harness.core.runRound();

      expect(harness.core.wasRemovedByOwnAccount(_boardId), isFalse);
    });

    for (final nextAccountId in [null, 'other-account']) {
      test('forgets the removal by the own account when the account becomes '
          '$nextAccountId', () async {
        answerRemovedBoard(removedByOwnAccount: true);
        await harness.core.runRound();
        expect(harness.core.wasRemovedByOwnAccount(_boardId), isTrue);

        await harness.core.adoptAccount(nextAccountId);

        expect(harness.core.wasRemovedByOwnAccount(_boardId), isFalse);
      });
    }

    test('forgets a held command of it, so no hold remains', () async {
      await harness.setField(
        testCard,
        'card-2',
        'Soy milk',
        scopeId: _boardId,
        hold: const Duration(seconds: 2),
      );
      answerRemovedBoard(removedByOwnAccount: false);

      await harness.core.runRound();

      expect(harness.core.heldCommandsRemaining(), isNull);
      expect(harness.core.releaseHeldCommands(), isFalse);
      expect(harness.core.hasReleasedHeldCommands(), isFalse);
    });
  });

  group('runRound with the rejected creation of a board', () {
    setUp(() async {
      await harness.completeFirstRound();
      await harness.create(testBoard, _boardId, 'Groceries', scopeId: _boardId);
      await harness.create(testCard, 'card-1', 'Milk', scopeId: _boardId);
      await harness.create(testCard, 'card-2', 'Bread', scopeId: _boardId);
    });

    Map<String, Object?> rejectAll(
      RequestBody requestBody, {
      Map<String, Object?> Function(String commandId) result = _rejection,
      bool namesBoard = true,
      bool coversAllScopes = false,
    }) => harness.response(
      token: 'second-token',
      results: [
        for (final commandId in sentCommandIds(requestBody)) result(commandId),
      ],
      coversAllScopes: coversAllScopes,
      scopes: [
        if (coversAllScopes) scopeBlock(personalScopeId, fullState: true),
      ],
      removedScopes: [
        if (namesBoard) {'scopeId': _boardId, 'removedByOwnAccount': false},
      ],
    );

    Future<void> expectOnlyRejectionNotice() async {
      expect(await harness.readScopeIds(), [personalScopeId]);
      expect(await testBoard.readRecords(harness.database), isEmpty);
      expect(await testCard.readRecords(harness.database), isEmpty);
      expect(await harness.readCommands(), isEmpty);
      final [notice] = await harness.core.watchNotices().first;
      expect(
        (notice.kind, notice.scopeId, notice.reason, notice.label),
        (
          SyncNoticeKind.rejectedCommand,
          _boardId,
          'accountMayNotWrite',
          'Groceries',
        ),
      );
      expect(harness.core.wasRemovedByOwnAccount(_boardId), isTrue);
    }

    test('because the account may not write leaves one notice with the reason '
        'instead of the one of a removal', () async {
      harness.server.answer(rejectAll);

      await harness.core.runRound();

      await expectOnlyRejectionNotice();
    });

    test('whose first answer was lost leaves the same notice', () async {
      harness.server.answer(
        (requestBody) => rejectAll(requestBody, result: _repeatedRejection),
      );

      await harness.core.runRound();

      await expectOnlyRejectionNotice();
    });

    test('leaves the same notice when a response covering all scopes only '
        'lacks the board', () async {
      harness.server.answer(
        (requestBody) =>
            rejectAll(requestBody, namesBoard: false, coversAllScopes: true),
      );

      await harness.core.runRound();

      await expectOnlyRejectionNotice();
    });

    test(
      'also drops the changes of the board made during the request',
      () async {
        final held = harness.server.answerAfterRelease(rejectAll);
        final round = harness.core.runRound();
        await held.arrived;
        await harness.create(testCard, 'card-3', 'Eggs', scopeId: _boardId);
        held.release();

        await round;

        await expectOnlyRejectionNotice();
      },
    );

    test('for another reason leaves the notice of a removal', () async {
      harness.server.answer(
        (requestBody) => rejectAll(
          requestBody,
          result: (commandId) => _rejection(commandId, reason: 'limitExceeded'),
        ),
      );

      await harness.core.runRound();

      final [notice] = await harness.core.watchNotices().first;
      expect(
        (notice.kind, notice.scopeId, notice.label),
        (SyncNoticeKind.removedScope, _boardId, 'Groceries'),
      );
      expect(harness.core.wasRemovedByOwnAccount(_boardId), isFalse);
    });
  });

  test('runRound after a board was created, filled and deleted offline leaves '
      'nothing of it on the device', () async {
    await harness.completeFirstRound();
    await harness.create(testBoard, _boardId, 'Party', scopeId: _boardId);
    await harness.create(testCard, 'card-1', 'Cake', scopeId: _boardId);
    await harness.create(testCard, 'card-2', 'Juice', scopeId: _boardId);
    await harness.delete(testBoard, _boardId, scopeId: _boardId);
    harness.server.answer(
      (requestBody) => harness.response(
        token: 'second-token',
        results: [
          for (final commandId in sentCommandIds(requestBody))
            commandResult(commandId, 'applied'),
        ],
        removedScopes: [
          {'scopeId': _boardId, 'removedByOwnAccount': true},
        ],
      ),
    );

    await harness.core.runRound();

    expect(sentCommandIds(harness.server.requestBodies.last), hasLength(4));
    expect(await harness.readScopeIds(), [personalScopeId]);
    expect(await testBoard.readRecords(harness.database), isEmpty);
    expect(await testCard.readRecords(harness.database), isEmpty);
    expect(await harness.readCommands(), isEmpty);
    expect(await harness.core.watchNotices().first, isEmpty);
  });

  test(
    'runRound after the server rejects a board deleted offline brings it back '
    'with all cards and members',
    () async {
      await harness.completeFirstRound(scopes: [boardBlock()]);
      await harness.delete(testBoard, _boardId, scopeId: _boardId);
      final boardsAfterDelete = await testBoard.readRecords(harness.database);
      final [command] = await harness.readCommands();
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          results: [commandResult(command.id, 'rejected', reason: 'noAccess')],
          scopes: [boardBlock()],
        ),
      );

      await harness.core.runRound();

      expect(boardsAfterDelete, isEmpty);
      expect(await testBoard.readRecords(harness.database), {
        _boardId: 'Groceries',
      });
      expect(await testCard.readRecords(harness.database), {
        'card-1': 'Milk',
        'card-2': 'Bread',
      });
      expect(await memberIdsOfBoard(), ['other-member', 'own-member']);
      final [notice] = await harness.core.watchNotices().first;
      expect(
        (notice.kind, notice.reason),
        (SyncNoticeKind.rejectedCommand, 'noAccess'),
      );
    },
  );
}
