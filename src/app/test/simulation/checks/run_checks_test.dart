import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../device/device_snapshot.dart';
import '../recording/account_access/account_access_history.dart';
import 'device_observation.dart';
import 'expected_rows.dart';
import 'expected_state.dart';
import 'failure_matcher.dart';
import 'recorded_exchanges.dart';
import 'run_checks.dart';

SyncCommand _queued(Json command, {int sequence = 1}) => SyncCommand(
  sequence: sequence,
  id: command['id']! as String,
  kind: command['kind']! as String,
  scopeId: command['scopeId']! as String,
  dataType: command['dataType']! as String,
  recordId: command['recordId']! as String,
  fields: switch (command['fields']) {
    null => null,
    final fields => jsonEncode(fields),
  },
  time: command['time']! as int,
  failedAttempts: 0,
);

const _rejectionNotice = SyncNoticeRow(
  id: 1,
  kind: 'rejectedCommand',
  scopeId: 'list',
  dataType: 'shoppingListItem',
  recordId: 'item',
  commandKind: 'setFields',
  reason: 'clockAhead',
  createdAt: 1,
);

const _removalNotice = SyncNoticeRow(
  id: 2,
  kind: 'removedScope',
  scopeId: 'new',
  label: 'Markt',
  createdAt: 1,
);

const _parkingNotice = SyncNoticeRow(
  id: 3,
  kind: 'parkedCommand',
  scopeId: 'list',
  dataType: 'shoppingListItem',
  recordId: 'item',
  commandKind: 'setFields',
  createdAt: 1,
);
const _parkingProblem =
    'problem Parked a sync command: shoppingListItem setFields (failed repeatedly)';

final _rename = itemCommand(
  'rename',
  kind: 'setFields',
  time: 3000,
  fields: {'name': 'Sojamilch'},
);

final _renameAhead = {..._rename, 'time': 400000};

final _createListAhead = listCommand(
  'create new list',
  kind: 'create',
  listId: 'new',
  time: 400000,
  fields: {'name': 'Markt'},
);

const _ownRemoval = {'scopeId': 'list', 'removedByOwnAccount': true};

void main() {
  late ExchangeRecorder recorder;
  late RunChecks checks;

  setUp(() {
    recorder = ExchangeRecorder();
    checks = RunChecks(
      recorder.book,
      onRejection: (_) {},
      onSharingEffect: (_) {},
    );
    recorder.record(
      commands: [
        listCommand('create list', kind: 'create', fields: {'name': 'Einkauf'}),
        itemCommand(
          'create item',
          kind: 'create',
          fields: {
            'name': 'Milch',
            'quantity': null,
            'unit': null,
            'category': 'dairy',
            'language': 'de',
          },
        ),
      ],
      scopes: [personalBlock(), listBlock('list')],
    );
  });

  DeviceSnapshot serverState({String userName = defaultUserName}) {
    final state = ExpectedState(accountAccess: recorder.book.accountAccess);
    recorder.book.exchanges.forEach(state.apply);
    return state.snapshot(userName);
  }

  DeviceSnapshot withItem(Json changes) {
    final snapshot = serverState();
    final items = snapshot['shopping_list_items']!;
    items['item'] = {...items['item']!, ...changes};
    return snapshot;
  }

  DeviceObservation observed({
    String name = 'device a',
    String userName = defaultUserName,
    bool isSignedIn = true,
    DeviceSnapshot? snapshot,
    List<SyncCommand> queue = const [],
    List<SyncNoticeRow> notices = const [],
    List<String> problems = const [],
    int truncatedAnswerCount = 0,
  }) => (
    name: name,
    userName: userName,
    isSignedIn: isSignedIn,
    snapshot: snapshot ?? serverState(),
    queue: queue,
    notices: notices,
    problems: problems,
    truncatedAnswerCount: truncatedAnswerCount,
    parkedCommands: recorder.book.parkedCommandsOf(name),
  );

  group('shown state', () {
    test('checkStep_StateOfServer_Passes', () {
      expect(() => checks.checkStep(observed()), returnsNormally);
    });

    test('checkStep_DeviationFromServer_NamesRecordAndField', () {
      expect(
        () => checks.checkStep(observed(snapshot: withItem({'name': 'Brot'}))),
        reports(['shown state', 'item.name', '"Brot"', '"Milch"']),
      );
    });

    test('checkStep_ChangeOfOtherDevice_IsExpectedOnlyAfterNextResponse', () {
      final before = serverState();
      recorder.record(deviceName: 'device b', commands: [_rename]);

      checks.checkStep(observed(snapshot: before));
      recorder.record();
      expect(
        () => checks.checkStep(observed(snapshot: before)),
        reports(['item.name']),
      );
    });

    test('checkStep_FailedRequest_KeepsEarlierState', () {
      final before = serverState();
      recorder
        ..record(deviceName: 'device b', commands: [_rename])
        ..record(statusCode: 503);

      expect(
        () => checks.checkStep(observed(snapshot: before)),
        returnsNormally,
      );
    });

    test('checkStep_LostAnswer_KeepsEarlierState', () {
      final before = serverState();
      recorder
        ..record(deviceName: 'device b', commands: [_rename])
        ..record(isReceived: false);

      checks.checkStep(observed(snapshot: before));
      expect(
        () => checks.checkStep(observed()),
        reports(['shown state', 'item.name']),
      );
    });

    test('checkStep_SignedOutDevice_HasToBeEmpty', () {
      final state = serverState();

      checks.checkStep(
        observed(
          isSignedIn: false,
          snapshot: ExpectedState().snapshot(defaultUserName),
        ),
      );
      expect(
        () => checks.checkStep(observed(isSignedIn: false, snapshot: state)),
        reports(['shopping_lists list']),
      );
    });
  });

  group('queued commands', () {
    test('checkStep_QueuedRename_IsPartOfShownState', () {
      expect(
        () => checks.checkStep(
          observed(
            snapshot: withItem({'name': 'Sojamilch', 'changedAt': 3000}),
            queue: [_queued(_rename)],
          ),
        ),
        returnsNormally,
      );
    });

    test('checkStep_QueuedRenameNotShown_IsReported', () {
      expect(
        () => checks.checkStep(observed(queue: [_queued(_rename)])),
        reports(['item.name', '"Sojamilch"', '"Milch"']),
      );
    });

    test('checkStep_QueuedCreates_ShowListWithoutMembersAndItem', () {
      final snapshot = serverState();
      snapshot['shopping_lists']!['new'] = {'id': 'new', 'name': 'Markt'};
      snapshot['sync_scopes']!['new'] = {
        'scopeId': 'new',
        'kind': 'shoppingList',
      };
      snapshot['shopping_list_items']!['new item'] = {
        'id': 'new item',
        'scopeId': 'new',
        'name': 'Brot',
        'quantity': 2.0,
        'unit': null,
        'category': 'bakery',
        'checked': false,
        'aiPending': false,
        'language': 'de',
        'createdAt': 5000,
        'changedAt': 5000,
        'changedBy': null,
      };

      expect(
        () => checks.checkStep(
          observed(
            snapshot: snapshot,
            queue: [
              _queued({
                ...itemCommand(
                  'create new item',
                  kind: 'create',
                  time: 5000,
                  fields: {
                    'name': 'Brot',
                    'quantity': 2,
                    'unit': null,
                    'category': 'bakery',
                    'language': 'de',
                  },
                ),
                'scopeId': 'new',
                'recordId': 'new item',
              }, sequence: 2),
              _queued(
                listCommand(
                  'create new list',
                  kind: 'create',
                  listId: 'new',
                  fields: {'name': 'Markt'},
                ),
              ),
            ],
          ),
        ),
        returnsNormally,
      );
    });

    test('checkStep_SecondQueuedCreateOfSettings_KeepsUnsentSetting', () {
      Json settings(String id, Json fields) => {
        'id': id,
        'kind': 'create',
        'scopeId': personalScopeId,
        'dataType': 'accountSettings',
        'recordId': personalScopeId,
        'time': 3000,
        'fields': fields,
      };
      final snapshot = serverState();
      snapshot['account_settings']![personalScopeId] = {
        'scopeId': personalScopeId,
        'language': 'german',
        'sendErrorReports': true,
      };

      expect(
        () => checks.checkStep(
          observed(
            snapshot: snapshot,
            queue: [
              _queued(settings('language', {'language': 'german'})),
              _queued(
                settings('reports', {'sendErrorReports': true}),
                sequence: 2,
              ),
            ],
          ),
        ),
        returnsNormally,
      );
    });

    test('checkStep_QueuedNoteChanges_ArePartOfShownState', () {
      final queue = [
        _queued(noteCommand('note', kind: 'create', fields: {'title': 'Note'})),
        _queued(
          noteCommand(
            'style',
            kind: 'setFields',
            fields: {'color': 'red', 'weight': 2},
          ),
          sequence: 2,
        ),
      ];
      DeviceSnapshot withNote(Json changes) => serverState()
        ..['simulation_notes']!['note'] = {
          'id': 'note',
          'scopeId': personalScopeId,
          'title': 'Note',
          'color': 'red',
          'weight': 2.0,
          'pinned': false,
          ...changes,
        };

      expect(
        () => checks.checkStep(observed(snapshot: withNote({}), queue: queue)),
        returnsNormally,
      );
      for (final (field, value) in [
        ('title', 'Other'),
        ('color', null),
        ('weight', 0.5),
        ('pinned', true),
      ]) {
        expect(
          () => checks.checkStep(
            observed(snapshot: withNote({field: value}), queue: queue),
          ),
          reports(['shown state', 'note.$field']),
        );
      }
      expect(
        () => checks.checkStep(observed(queue: queue)),
        reports(['simulation_notes note: missing on device a']),
      );
    });

    test('checkStep_QueuedDeletionOfList_LeavesOnlyPersonalScope', () {
      final snapshot = serverState();
      for (final table in [
        'shopping_lists',
        'shopping_list_items',
        'sync_members',
      ]) {
        snapshot[table]!.clear();
      }
      snapshot['sync_scopes']!.remove('list');

      expect(
        () => checks.checkStep(
          observed(
            snapshot: snapshot,
            queue: [
              _queued(listCommand('delete', kind: 'delete')),
              _queued(_rename, sequence: 2),
            ],
          ),
        ),
        returnsNormally,
      );
    });
  });

  group('results', () {
    test('checkStep_CommandWithoutResult_IsReported', () {
      recorder.record(commands: [_rename], results: []);

      expect(
        () => checks.checkStep(observed()),
        reports(['results', 'rename']),
      );
    });

    test('checkStep_TwoDifferentFinalResults_AreReported', () {
      recorder
        ..record(commands: [_rename])
        ..record(
          commands: [_rename],
          results: [repeatedResultOf(_rename, 'rejected', reason: 'invalid')],
        );

      expect(
        () => checks.checkStep(observed()),
        reports(['results', 'rename', 'applied', 'rejected invalid']),
      );
    });

    test('checkStep_LostAnswerWithoutResult_IsReported', () {
      recorder.record(commands: [_rename], results: [], isReceived: false);

      expect(
        () => checks.checkStep(observed(snapshot: serverState())),
        reports(['results', 'rename']),
      );
    });

    test('checkStep_LostResultDiffersFromRepetition_IsReported', () {
      recorder
        ..record(commands: [_rename], isReceived: false)
        ..record(
          commands: [_rename],
          results: [repeatedResultOf(_rename, 'ignored')],
        );

      expect(
        () => checks.checkStep(observed()),
        reports(['results', 'rename', 'applied', 'ignored']),
      );
    });

    test('checkStep_FailureBeforeFinalResult_Passes', () {
      recorder
        ..record(commands: [_rename], results: [resultOf(_rename, 'failed')])
        ..record(commands: [_rename]);

      expect(() => checks.checkStep(observed()), returnsNormally);
    });
  });

  group('clock jump', () {
    const serverTime = 5000000;
    final notice = _rejectionNotice.copyWith(reason: const Value('tooOld'));

    void jump() {
      recorder.book.noteClockJump();
      checks.noteClockJump();
    }

    void rejectRenameAnew() => recorder.record(
      commands: [_rename],
      results: [resultOf(_rename, 'rejected', reason: 'tooOld')],
      serverTime: serverTime,
    );

    void loseAnswerToRename() {
      final before = serverState();
      recorder.record(commands: [_rename], isReceived: false);
      checks.checkStep(
        observed(
          snapshot: before
            ..['shopping_list_items']!['item']!.addAll({
              'name': 'Sojamilch',
              'changedAt': 3000,
            }),
          queue: [_queued(_rename)],
        ),
      );
    }

    test('checkStep_AppliedCommandRejectedAnew_KeepsItsEffect', () {
      loseAnswerToRename();
      jump();
      rejectRenameAnew();

      expect(serverState(), withItem({'name': 'Sojamilch'}));
      checks.checkStep(observed(notices: [notice]));
      expect(
        () => checks.checkStep(observed()),
        reports(['notices', 'missing', 'tooOld']),
      );
    });

    test('checkStep_NewDecision_BindsAgain', () {
      loseAnswerToRename();
      jump();
      rejectRenameAnew();
      recorder.record(
        commands: [_rename],
        results: [repeatedResultOf(_rename, 'ignored')],
        serverTime: serverTime,
      );

      expect(
        () => checks.checkStep(observed(notices: [notice])),
        reports(['results', 'rename', 'rejected tooOld', 'ignored']),
      );
    });

    test('checkStep_AppliedDeletionOfAListRejectedAnew_IsReported', () {
      final deletion = listCommand('delete', kind: 'delete');
      recorder.record(
        commands: [deletion],
        removedScopes: [_ownRemoval],
        isReceived: false,
      );
      jump();
      recorder.record(
        commands: [deletion],
        results: [repeatedResultOf(deletion, 'rejected', reason: 'tooOld')],
        serverTime: serverTime,
      );

      expect(
        () => checks.checkStep(observed()),
        reports(['results', 'delete', 'applied', 'rejected tooOld']),
      );
    });

    group('forgotten deletion', () {
      final deletion = itemCommand('delete item', kind: 'delete');

      /// The next answer to device a, whose request carries a token.
      void answer({
        List<Json> scopes = const [],
        List<Json> removedScopes = const [],
        bool hasToken = true,
      }) => recorder.record(
        hasToken: hasToken,
        scopes: scopes,
        removedScopes: removedScopes,
        serverTime: serverTime,
      );

      void deleteItemElsewhere() =>
          recorder.record(deviceName: 'device b', commands: [deletion]);

      final missing = reports(['full state', 'device a', 'scope list']);

      test('checkStep_WithoutFullState_IsReported', () {
        deleteItemElsewhere();
        jump();
        answer(scopes: [listBlock('list')]);

        expect(() => checks.checkStep(observed()), missing);
      });

      test('checkStep_ScopeNotNamed_IsReported', () {
        deleteItemElsewhere();
        jump();
        answer();

        expect(() => checks.checkStep(observed()), missing);
      });

      test('checkStep_LostAnswerInBetween_StillDemandsTheFullState', () {
        deleteItemElsewhere();
        jump();
        recorder.record(hasToken: true, isReceived: false);
        answer();

        expect(() => checks.checkStep(observed()), missing);
      });

      test('checkStep_WithFullState_PassesAndDemandsNoOther', () {
        deleteItemElsewhere();
        jump();
        answer(scopes: [listBlock('list', fullState: true)]);
        answer();

        expect(() => checks.checkStep(observed()), returnsNormally);
      });

      test('checkStep_DeletionByTheServer_DemandsTheFullState', () {
        checks.noteServerWrite(
          serverWriteOf(noteCommand('note', kind: 'delete'), 'applied'),
          userName: defaultUserName,
        );
        jump();
        answer();

        expect(
          () => checks.checkStep(observed()),
          reports(['full state', 'scope $personalScopeId']),
        );
      });

      test('checkStep_RequestWithoutToken_DemandsNoFullState', () {
        deleteItemElsewhere();
        jump();
        answer(hasToken: false);

        expect(() => checks.checkStep(observed()), returnsNormally);
      });

      test('checkStep_AnswerBetweenDeletionAndJump_DemandsNoFullState', () {
        deleteItemElsewhere();
        answer();
        jump();
        answer();

        expect(() => checks.checkStep(observed()), returnsNormally);
      });

      test('checkStep_DeletionAfterTheJump_DemandsNoFullState', () {
        final newDeletion = {...deletion, 'time': serverTime};
        jump();
        recorder.record(
          deviceName: 'device b',
          commands: [newDeletion],
          serverTime: serverTime,
        );
        answer();

        expect(() => checks.checkStep(observed()), returnsNormally);
      });

      test('checkStep_DeletedList_DemandsNoFullState', () {
        recorder.record(
          deviceName: 'device b',
          commands: [listCommand('delete', kind: 'delete')],
        );
        jump();
        answer(removedScopes: [_ownRemoval]);

        expect(() => checks.checkStep(observed()), returnsNormally);
      });
    });
  });

  group('restore', () {
    final newToken = tokenOf(const {}, databaseIdentity: 2);
    final deletion = listCommand('delete', kind: 'delete');

    void takeSnapshot() {
      recorder.book.noteServerSnapshot();
      checks.noteServerSnapshot();
    }

    void restore() {
      recorder.book.noteServerRestore();
      checks.noteServerRestore();
    }

    /// The first answer after the restore.
    void answerInFull({List<Json> commands = const []}) => recorder.record(
      commands: commands,
      hasToken: true,
      coversAllScopes: true,
      scopes: [
        personalBlock(fullState: true),
        listBlock('list', fullState: true),
      ],
      token: newToken,
    );

    test('checkStep_ChangeSinceTheSnapshot_IsShownOnlyUntilTheNextAnswer', () {
      final inSnapshot = serverState();
      takeSnapshot();
      recorder.record(commands: [_rename]);
      final before = serverState();
      restore();

      checks.checkStep(observed(snapshot: before));
      answerInFull();
      expect(
        () => checks.checkStep(observed(snapshot: before)),
        reports(['shown state', 'item.name', '"Sojamilch"', '"Milch"']),
      );
      checks.checkStep(observed(snapshot: inSnapshot));
    });

    test('checkStep_ListDeletedSinceTheSnapshot_IsBack', () {
      final inSnapshot = serverState();
      takeSnapshot();
      recorder.record(commands: [deletion], removedScopes: [_ownRemoval]);
      restore();
      answerInFull();

      expect(
        () => checks.checkStep(observed(snapshot: inSnapshot)),
        returnsNormally,
      );
    });

    test('checkStep_ForgottenCommand_IsDecidedAnew', () {
      takeSnapshot();
      recorder.record(commands: [_rename], isReceived: false);
      restore();
      answerInFull(commands: [_rename]);

      expect(
        () => checks.checkStep(
          observed(
            snapshot: withItem({'name': 'Sojamilch', 'changedAt': 3000}),
          ),
        ),
        returnsNormally,
      );
    });

    test('checkStep_CommandRejectedSinceTheSnapshot_MayBeApplied', () {
      final renamed = withItem({'name': 'Sojamilch', 'changedAt': 3000});
      takeSnapshot();
      recorder
        ..record(deviceName: 'device b', commands: [deletion])
        ..record(
          commands: [_rename],
          results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
          removedScopes: [_ownRemoval],
          isReceived: false,
        );
      restore();
      answerInFull(commands: [_rename]);

      expect(
        () => checks.checkStep(observed(snapshot: renamed)),
        returnsNormally,
      );
    });

    test('checkStep_DecisionFromBeforeTheSnapshot_StillBinds', () {
      recorder.record(commands: [_rename], isReceived: false);
      takeSnapshot();
      restore();
      recorder.record(
        commands: [_rename],
        results: [repeatedResultOf(_rename, 'ignored')],
        token: newToken,
      );

      expect(
        () => checks.checkStep(observed()),
        reports(['results', 'rename', 'applied', 'ignored']),
      );
    });

    test('checkStep_RecreatedList_IsLostNoMore', () {
      final create = listCommand(
        'create new list',
        kind: 'create',
        listId: 'new',
        fields: {'name': 'Markt'},
      );
      takeSnapshot();
      recorder.record(commands: [create], isReceived: false);
      restore();
      recorder
        ..record(commands: [create], token: newToken)
        ..record(
          removedScopes: [
            {'scopeId': 'new', 'removedByOwnAccount': false},
          ],
          token: newToken,
        );

      expect(
        () => checks.checkStep(observed(notices: [_removalNotice])),
        reports(['decisions', 'scope new', 'no restore lost it']),
      );
    });

    group('identity', () {
      void recordAnswer({
        String deviceName = 'device a',
        bool hasToken = true,
        bool coversAllScopes = true,
        bool isFullState = true,
        bool isReceived = true,
        int databaseIdentity = 2,
      }) => recorder.record(
        deviceName: deviceName,
        hasToken: hasToken,
        coversAllScopes: coversAllScopes,
        scopes: [
          personalBlock(fullState: true),
          listBlock('list', fullState: isFullState),
        ],
        isReceived: isReceived,
        token: tokenOf(const {}, databaseIdentity: databaseIdentity),
      );

      void goBack() {
        takeSnapshot();
        restore();
      }

      Matcher reportsIdentity(String text) => reports(['identity', text]);

      test('checkStep_ChangeWithoutRestore_IsReported', () {
        recordAnswer();

        expect(
          () => checks.checkStep(observed()),
          reportsIdentity('the identity of the database changed'),
        );
      });

      test('checkStep_FormerIdentityAfterTheRestore_IsReported', () {
        goBack();
        recordAnswer(databaseIdentity: 1);

        expect(
          () => checks.checkStep(observed()),
          reportsIdentity('kept its identity'),
        );
      });

      test('checkStep_OtherIdentityForAnotherDevice_IsReported', () {
        goBack();
        recordAnswer();
        recordAnswer(deviceName: 'device b', databaseIdentity: 3);

        expect(
          () => checks.checkStep(observed()),
          reportsIdentity('device b: the identity of the database changed'),
        );
      });

      test('checkStep_FirstAnswerNotInFull_IsReportedForEachDevice', () {
        for (final (deviceName, coversAllScopes, isFullState) in [
          ('device a', false, true),
          ('device b', true, false),
        ]) {
          goBack();
          recordAnswer(
            deviceName: deviceName,
            coversAllScopes: coversAllScopes,
            isFullState: isFullState,
            databaseIdentity: deviceName == 'device a' ? 2 : 3,
          );

          expect(
            () => checks.checkStep(observed()),
            reportsIdentity('$deviceName: the first answer since the restore'),
          );
        }
      });

      test('checkStep_LostAnswerInBetween_StillDemandsEverythingInFull', () {
        goBack();
        recordAnswer(isReceived: false);
        recordAnswer(coversAllScopes: false);

        expect(
          () => checks.checkStep(observed()),
          reportsIdentity('the first answer since the restore'),
        );
      });

      test('checkStep_LaterAnswerOrRequestWithoutToken_NeedsNoFullState', () {
        goBack();
        recordAnswer();
        recordAnswer(coversAllScopes: false, isFullState: false);
        recordAnswer(
          deviceName: 'device b',
          hasToken: false,
          coversAllScopes: false,
        );

        expect(() => checks.checkStep(observed()), returnsNormally);
      });
    });
  });

  group('notices', () {
    void rejectRename() => recorder.record(
      commands: [_renameAhead],
      results: [resultOf(_renameAhead, 'rejected', reason: 'clockAhead')],
    );

    void rejectList({required bool isReceived}) => recorder.record(
      commands: [_createListAhead],
      results: [resultOf(_createListAhead, 'rejected', reason: 'clockAhead')],
      removedScopes: [
        {'scopeId': 'new', 'removedByOwnAccount': false},
      ],
      isReceived: isReceived,
    );

    void queueWithWrongClock(Json command, DeviceSnapshot snapshot) {
      checks
        ..noteClockChange('device a')
        ..checkStep(observed(snapshot: snapshot, queue: [_queued(command)]));
    }

    void queueRename() => queueWithWrongClock(
      _renameAhead,
      withItem({'name': 'Sojamilch', 'changedAt': 400000}),
    );

    void queueList() {
      final snapshot = serverState();
      snapshot['shopping_lists']!['new'] = {'id': 'new', 'name': 'Markt'};
      snapshot['sync_scopes']!['new'] = {
        'scopeId': 'new',
        'kind': 'shoppingList',
      };
      queueWithWrongClock(_createListAhead, snapshot);
    }

    test('checkStep_RejectedCommand_DemandsExactlyOneNotice', () {
      queueRename();
      rejectRename();

      checks.checkStep(observed(notices: [_rejectionNotice]));
      expect(
        () => checks.checkStep(observed()),
        reports(['notices', 'missing', 'rejectedCommand']),
      );
      expect(
        () => checks.checkStep(
          observed(notices: [_rejectionNotice, _rejectionNotice]),
        ),
        reports(['notices', 'superfluous', 'rejectedCommand']),
      );
    });

    test('checkStep_RejectionInLostAnswer_DemandsNoticeOnlyOnceReceived', () {
      queueRename();
      recorder.record(
        commands: [_renameAhead],
        results: [resultOf(_renameAhead, 'rejected', reason: 'clockAhead')],
        isReceived: false,
      );
      // Reads the lost answer on its own, as a step of the run does.
      checks.checkStep(observed());

      for (var round = 0; round < 2; round++) {
        recorder.record(
          commands: [_renameAhead],
          results: [
            repeatedResultOf(_renameAhead, 'rejected', reason: 'clockAhead'),
          ],
        );
      }

      checks.checkStep(observed(notices: [_rejectionNotice]));
      expect(
        () => checks.checkStep(observed()),
        reports(['missing', 'rejectedCommand']),
      );
    });

    test('checkStep_ScopeRemovedInLostAnswer_DemandsNoticeOnlyOnce', () {
      queueList();
      rejectList(isReceived: false);
      checks.checkStep(observed());

      recorder.record(
        commands: [_createListAhead],
        results: [
          repeatedResultOf(_createListAhead, 'rejected', reason: 'clockAhead'),
        ],
        removedScopes: [
          {'scopeId': 'new', 'removedByOwnAccount': false},
        ],
      );

      expect(
        () => checks.checkStep(observed(notices: [_removalNotice])),
        returnsNormally,
      );
    });

    test('checkStep_NoticeWithOtherReason_IsReported', () {
      queueRename();
      rejectRename();

      expect(
        () => checks.checkStep(
          observed(
            notices: [_rejectionNotice.copyWith(reason: const Value('tooOld'))],
          ),
        ),
        reports(['missing', 'clockAhead', 'superfluous', 'tooOld']),
      );
    });

    test('checkStep_ListDeletedByOwnAccount_DemandsNoNotice', () {
      recorder
        ..record(
          deviceName: 'device b',
          commands: [listCommand('delete', kind: 'delete')],
        )
        ..record(
          commands: [_rename],
          results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
          removedScopes: [
            {'scopeId': 'list', 'removedByOwnAccount': true},
          ],
        );

      checks.checkStep(observed());
      expect(
        () => checks.checkStep(
          observed(
            notices: [
              _rejectionNotice.copyWith(reason: const Value('noAccess')),
            ],
          ),
        ),
        reports(['superfluous']),
      );
    });

    test('checkStep_RejectedCreateOfList_DemandsOnlyRemovalNotice', () {
      queueList();
      rejectList(isReceived: true);

      checks.checkStep(observed(notices: [_removalNotice]));
      expect(() => checks.checkStep(observed()), reports(['removedScope']));
    });

    test('checkStep_SettingTheAccountMayNotWrite_DemandsNoNotice', () {
      final setting = {
        'id': 'language',
        'kind': 'create',
        'scopeId': personalScopeId,
        'dataType': 'accountSettings',
        'recordId': personalScopeId,
        'time': 3000,
        'fields': {'language': 'german'},
      };
      recorder
        ..changeAccess(withoutWriting)
        ..record(
          commands: [setting],
          results: [
            resultOf(setting, 'rejected', reason: 'accountMayNotWrite'),
          ],
        );

      checks.checkStep(observed());
      expect(
        () => checks.checkStep(
          observed(
            notices: [
              const SyncNoticeRow(
                id: 1,
                kind: 'rejectedCommand',
                scopeId: personalScopeId,
                dataType: 'accountSettings',
                recordId: personalScopeId,
                commandKind: 'create',
                reason: 'accountMayNotWrite',
                createdAt: 1,
              ),
            ],
          ),
        ),
        reports(['superfluous', 'accountSettings']),
      );
    });

    test('checkStep_ItemTheAccountMayNotWrite_DemandsItsNotice', () {
      recorder
        ..changeAccess(withoutWriting)
        ..record(
          commands: [_rename],
          results: [
            resultOf(_rename, 'rejected', reason: 'accountMayNotWrite'),
          ],
        );

      checks.checkStep(
        observed(
          notices: [
            _rejectionNotice.copyWith(
              reason: const Value('accountMayNotWrite'),
            ),
          ],
        ),
      );
      expect(
        () => checks.checkStep(observed()),
        reports(['missing rejectedCommand', 'accountMayNotWrite']),
      );
    });

    group('list the account may not create', () {
      final createList = {..._createListAhead, 'time': 3000};
      final createItem = {
        ...itemCommand('create new item', kind: 'create', fields: const {}),
        'scopeId': 'new',
        'recordId': 'new item',
      };
      const notice = SyncNoticeRow(
        id: 1,
        kind: 'rejectedCommand',
        scopeId: 'new',
        dataType: 'shoppingList',
        recordId: 'new',
        commandKind: 'create',
        reason: 'accountMayNotWrite',
        label: 'Markt',
        createdAt: 1,
      );

      setUp(() {
        recorder
          ..changeAccess(withoutWriting)
          ..record(
            commands: [createList, createItem],
            results: [
              for (final command in [createList, createItem])
                resultOf(command, 'rejected', reason: 'accountMayNotWrite'),
            ],
            removedScopes: [
              {'scopeId': 'new', 'removedByOwnAccount': false},
            ],
          );
      });

      test('checkStep_OneRejectionNotice_Passes', () {
        expect(
          () => checks.checkStep(observed(notices: [notice])),
          returnsNormally,
        );
      });

      test('checkStep_RemovalNoticeInstead_IsReported', () {
        expect(
          () => checks.checkStep(observed(notices: [_removalNotice])),
          reports(['missing rejectedCommand', 'superfluous removedScope']),
        );
      });

      test('checkStep_NoticeForItsItem_IsReported', () {
        expect(
          () => checks.checkStep(
            observed(
              notices: [
                notice,
                notice.copyWith(
                  dataType: const Value('shoppingListItem'),
                  recordId: const Value('new item'),
                ),
              ],
            ),
          ),
          reports(['superfluous rejectedCommand', 'new item']),
        );
      });
    });

    test('checkStep_UncreatedListMissingInTheFullAnswer_DemandsOneNotice', () {
      final createList = {..._createListAhead, 'time': 3000};
      final createItem = {
        ...itemCommand('create new item', kind: 'create', fields: const {}),
        'scopeId': 'new',
      };
      recorder
        ..changeAccess(withoutWriting)
        ..record(
          commands: [createList, createItem],
          results: [
            for (final command in [createList, createItem])
              resultOf(command, 'rejected', reason: 'accountMayNotWrite'),
          ],
          coversAllScopes: true,
          scopes: [
            personalBlock(access: withoutWriting, fullState: true),
            listBlock('list', fullState: true),
          ],
        );

      expect(
        () => checks.checkStep(observed()),
        throwsA(
          isA<TestFailure>().having(
            (failure) => 'missing'.allMatches(failure.message!).length,
            'missing notices',
            1,
          ),
        ),
      );
    });

    test('checkStep_RejectionOfOtherDevice_DemandsNoNotice', () {
      queueRename();
      recorder.record(deviceName: 'device b');
      rejectRename();

      expect(
        () => checks.checkStep(observed(name: 'device b')),
        returnsNormally,
      );
    });

    test('checkStep_SignOut_ClearsDemandedNotices', () {
      queueRename();
      rejectRename();
      checks.checkStep(
        observed(
          isSignedIn: false,
          snapshot: ExpectedState().snapshot(defaultUserName),
        ),
      );
      recorder.record();

      expect(() => checks.checkStep(observed()), returnsNormally);
    });

    test('checkStep_RejectionWithoutClockChange_IsReported', () {
      checks.checkStep(
        observed(
          snapshot: withItem({'name': 'Sojamilch', 'changedAt': 400000}),
          queue: [_queued(_renameAhead)],
        ),
      );
      rejectRename();

      expect(
        () => checks.checkStep(observed(notices: [_rejectionNotice])),
        reports(['decisions', 'rename', 'clock of its device was corrected']),
      );
    });

    test('checkStep_AnswerInStepOfNewCommand_LeavesItsClockUncorrected', () {
      checks.noteClockChange('device a');
      recorder.record();
      checks.checkStep(
        observed(
          snapshot: withItem({'name': 'Sojamilch', 'changedAt': 400000}),
          queue: [_queued(_renameAhead)],
        ),
      );
      rejectRename();

      expect(
        () => checks.checkStep(observed(notices: [_rejectionNotice])),
        returnsNormally,
      );
    });
  });

  test('noteServerWrite_Creation_IsExpectedOnlyAfterNextResponse', () {
    final before = serverState();
    // Not yet read, but answered before the write.
    recorder.record();
    checks.noteServerWrite(
      serverWriteOf(
        noteCommand('create', kind: 'create', fields: {'title': 'Server'}),
        'applied',
      ),
      userName: defaultUserName,
    );

    checks.checkStep(observed(snapshot: before));
    recorder.record();
    expect(
      () => checks.checkStep(observed(snapshot: before)),
      reports(['simulation_notes note: missing on device a']),
    );
  });

  test('checkStep_ReportedProblem_IsReported', () {
    expect(
      () => checks.checkStep(
        observed(problems: ['problem Skipped a sync record']),
      ),
      reports(['reported problems', 'Skipped a sync record']),
    );
  });

  group('parked command', () {
    setUp(() => recorder.park(_rename));

    test('checkStep_NoticeProblemAndRevertedEffect_Passes', () {
      expect(
        () => checks.checkStep(
          observed(notices: [_parkingNotice], problems: [_parkingProblem]),
        ),
        returnsNormally,
      );
    });

    test('checkStep_MissingNotice_IsReported', () {
      expect(
        () => checks.checkStep(observed(problems: [_parkingProblem])),
        reports(['notices', 'missing', 'parkedCommand', 'item']),
      );
    });

    test('checkStep_SecondNotice_IsReported', () {
      expect(
        () => checks.checkStep(
          observed(
            notices: [_parkingNotice, _parkingNotice],
            problems: [_parkingProblem],
          ),
        ),
        reports(['notices', 'superfluous', 'parkedCommand']),
      );
    });

    test('checkStep_NoticeOfAnotherKind_IsReported', () {
      expect(
        () => checks.checkStep(
          observed(
            notices: [_parkingNotice.copyWith(kind: 'rejectedCommand')],
            problems: [_parkingProblem],
          ),
        ),
        reports(['missing parkedCommand', 'superfluous rejectedCommand']),
      );
    });

    test('checkStep_MissingProblem_IsReported', () {
      expect(
        () => checks.checkStep(observed(notices: [_parkingNotice])),
        reports(['reported problems', 'missing', 'Parked a sync command']),
      );
    });

    test('checkStep_SecondProblem_IsReported', () {
      expect(
        () => checks.checkStep(
          observed(
            notices: [_parkingNotice],
            problems: [_parkingProblem, _parkingProblem],
          ),
        ),
        reports(['reported problems', 'Parked a sync command']),
      );
    });

    test('checkStep_EffectStillShown_IsReported', () {
      expect(
        () => checks.checkStep(
          observed(
            snapshot: withItem({'name': 'Sojamilch'}),
            notices: [_parkingNotice],
            problems: [_parkingProblem],
          ),
        ),
        reports(['shown state', 'item.name']),
      );
    });
  });

  group('unreadable responses', () {
    const unreadable = 'problem Received an unreadable sync response';

    test('checkStep_OnePerTruncatedAnswer_Passes', () {
      expect(
        () => checks.checkStep(
          observed(problems: [unreadable, unreadable], truncatedAnswerCount: 2),
        ),
        returnsNormally,
      );
    });

    test('checkStep_MoreThanTruncatedAnswers_IsReported', () {
      expect(
        () => checks.checkStep(
          observed(problems: [unreadable, unreadable], truncatedAnswerCount: 1),
        ),
        reports(['reported problems', '2', '1']),
      );
    });

    test('checkStep_FewerThanTruncatedAnswers_IsReported', () {
      expect(
        () => checks.checkStep(observed(truncatedAnswerCount: 1)),
        reports(['reported problems', '0', '1']),
      );
    });

    test('checkStep_OtherProblemBesideTruncatedAnswer_IsReported', () {
      expect(
        () => checks.checkStep(
          observed(
            problems: [unreadable, 'problem Skipped a sync record'],
            truncatedAnswerCount: 1,
          ),
        ),
        reports(['reported problems', 'Skipped a sync record']),
      );
    });
  });

  group('checkEnd', () {
    test('DeviceBehindServer_IsReported', () {
      final before = serverState();
      recorder.record(deviceName: 'device b', commands: [_rename]);

      expect(
        () => checks.checkEnd([observed(snapshot: before)]),
        reports(['final state', 'device a', 'item.name']),
      );
    });

    test('QueuedCommand_IsReported', () {
      expect(
        () => checks.checkEnd([
          observed(
            snapshot: withItem({'name': 'Sojamilch', 'changedAt': 3000}),
            queue: [_queued(_rename)],
          ),
        ]),
        reports(['empty queue', 'rename']),
      );
    });

    test('ReportedProblem_IsReported', () {
      expect(
        () => checks.checkEnd([
          observed(problems: ['problem Skipped a sync record']),
        ]),
        reports(['reported problems', 'Skipped a sync record']),
      );
    });
  });

  group('account status', () {
    Json personalState(AccountAccess access) => personalBlock(access: access);

    DeviceSnapshot showing(AccountAccess access) =>
        serverState()
          ..['account_statuses']![personalScopeId] = statusRow(access: access);

    test('checkStep_StatusMissingAfterTheFirstAnswer_IsReported', () {
      expect(
        () => checks.checkStep(
          observed(snapshot: serverState()..['account_statuses']!.clear()),
        ),
        reports(['shown state', 'account_statuses', 'missing on device a']),
      );
    });

    test('checkStep_ChangedRights_AreShownOnlyAfterAReceivedAnswer', () {
      recorder
        ..changeAccess(withoutWriting)
        ..record(scopes: [personalState(withoutWriting)], isReceived: false);
      checks.checkStep(observed(snapshot: showing(fullAccountAccess)));

      recorder.record();
      checks.checkStep(observed(snapshot: showing(withoutWriting)));
      expect(
        () => checks.checkStep(observed(snapshot: showing(fullAccountAccess))),
        reports(['shown state', 'mayWrite']),
      );
    });

    test('checkStep_RightsChangedAfterTheReadAnswer_KeepItsStatus', () {
      recorder
        ..record()
        ..changeAccess(withoutWriting);

      expect(
        () => checks.checkStep(observed(snapshot: showing(fullAccountAccess))),
        returnsNormally,
      );
    });

    test('checkEnd_RightsNoDeviceLearned_AreReported', () {
      checks.checkStep(observed());
      recorder.changeAccess(withoutSharing);

      expect(
        () => checks.checkEnd([observed(snapshot: showing(fullAccountAccess))]),
        reports(['final state', 'mayShare']),
      );
    });

    group('after a restore', () {
      setUp(() {
        recorder.changeAccess(withoutSharing);
        recorder.record(scopes: [personalState(withoutSharing)]);
        recorder.book.noteServerSnapshot();
        checks.noteServerSnapshot();
        recorder.changeAccess(withoutWriting);
        recorder.book.noteServerRestore();
        checks.noteServerRestore();
      });

      void answer(AccountAccess access, {String status = 'rejected'}) =>
          recorder.record(
            commands: [_rename],
            results: [
              resultOf(
                _rename,
                status,
                reason: status == 'rejected' ? 'accountMayNotWrite' : null,
              ),
            ],
            hasToken: true,
            coversAllScopes: true,
            scopes: [
              personalBlock(access: access, fullState: true),
              listBlock('list', fullState: true),
            ],
            token: tokenOf(const {}, databaseIdentity: 2),
          );

      test('checkStep_RightsOfNow_Hold', () {
        checks.checkStep(observed(snapshot: showing(withoutSharing)));
        answer(withoutWriting);

        expect(
          () => checks.checkStep(
            observed(
              snapshot: showing(withoutWriting),
              notices: [
                _rejectionNotice.copyWith(
                  reason: const Value('accountMayNotWrite'),
                ),
              ],
            ),
          ),
          returnsNormally,
        );
      });

      test('checkStep_StatusOfTheSnapshot_IsReported', () {
        answer(withoutSharing);

        expect(
          () => checks.checkStep(observed(snapshot: showing(withoutSharing))),
          reports(['names another account status of user 1']),
        );
      });

      test('checkStep_CommandAppliedByTheRightOfTheSnapshot_IsReported', () {
        answer(withoutWriting, status: 'applied');

        expect(
          () => checks.checkStep(observed(snapshot: showing(withoutWriting))),
          reports(['rename', 'although the account may not write']),
        );
      });
    });
  });

  group('account', () {
    void endAccount() {
      checks
        ..checkStep(observed(isSignedIn: false, snapshot: emptySnapshot()))
        ..endAccount(defaultUserName);
    }

    void recordOtherAccount() => recorder.record(
      deviceName: 'device b',
      userName: 'user 2',
      scopes: [
        personalBlock(scopeId: 'other scope'),
        listBlock('other list', records: [listRecord('other list')]),
      ],
    );

    DeviceObservation observedOther() => observed(
      name: 'device b',
      userName: 'user 2',
      snapshot: serverState(userName: 'user 2'),
    );

    test('checkEnd_DevicesOfTwoUsers_AreComparedWithTheOwnView', () {
      recordOtherAccount();

      checks.checkEnd([observed(), observedOther()]);
      expect(
        () => checks.checkEnd([
          observed(snapshot: serverState(userName: 'user 2')),
        ]),
        reports(['final state', 'other list', 'missing on the expected state']),
      );
    });

    test('endAccount_ExchangesBefore_DoNotCountForItsUser', () {
      recordOtherAccount();
      endAccount();

      expect(
        () => checks.checkEnd([
          observed(snapshot: emptySnapshot()),
          observedOther(),
        ]),
        returnsNormally,
      );
    });

    test('endAccount_NextAccount_MayDoEverything', () {
      recorder
        ..changeAccess(withoutWriting)
        ..record(scopes: [personalBlock(access: withoutWriting)]);
      endAccount();
      recorder.record(
        scopes: [
          personalBlock(scopeId: 'next scope'),
          listBlock('next list', records: [listRecord('next list')]),
        ],
      );
      final snapshot = emptySnapshot();
      addListRows(snapshot, 'next list');
      addPersonalRows(snapshot, 'next scope');

      expect(
        () => checks.checkEnd([observed(snapshot: snapshot)]),
        returnsNormally,
      );
    });

    test('endAccount_PendingExchange_IsJudged', () {
      recorder.record(commands: [_rename], results: []);

      expect(
        () => checks.endAccount(defaultUserName),
        reports(['results', 'rename']),
      );
    });

    for (final (deviceName, userName) in [
      ('device a', 'user 1'),
      ('device b', 'user 2'),
    ]) {
      test('checkStep_ListOfTheEndedAccountNamedTo_${userName}_'
          'IsReported', () {
        recordOtherAccount();
        endAccount();
        recorder.record(
          deviceName: deviceName,
          userName: userName,
          scopes: [listBlock('list')],
        );

        expect(
          () => checks.checkStep(observed(snapshot: emptySnapshot())),
          reports(['former account', deviceName, 'names list of']),
        );
      });
    }

    test('checkStep_NextAccountBesideAnother_KeepsTheRulesOfBoth', () {
      recordOtherAccount();
      final other = observedOther();
      endAccount();
      recorder.record(
        scopes: [
          personalBlock(scopeId: 'next scope'),
          listBlock('next list', records: [listRecord('next list')]),
        ],
      );
      final next = emptySnapshot();
      addPersonalRows(next, 'next scope');
      addListRows(next, 'next list');
      recorder.record(
        deviceName: 'device b',
        userName: 'user 2',
        scopes: [listBlock('other list')],
      );

      expect(
        () => checks
          ..checkStep(observed(snapshot: next))
          ..checkEnd([observed(snapshot: next), other]),
        returnsNormally,
      );
    });
  });
}
