import 'package:app/app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../device/device_snapshot.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../recording/order/event_span.dart';
import '../device_observation.dart';
import '../expected_rows.dart';
import '../failure_matcher.dart';
import '../recorded_exchanges.dart';
import 'concurrent_checks.dart';

const _uuid = '0f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c90';

final _createList = listCommand(
  'create list',
  kind: 'create',
  fields: {'name': 'Einkauf'},
);
final _deleteList = listCommand('delete list', kind: 'delete', time: 3000);
final _rename = listCommand(
  'rename',
  kind: 'setFields',
  time: 2000,
  fields: {'name': 'Markt'},
);
final _renameAhead = {..._rename, 'time': 400000};
final _createNote = noteCommand(
  'create note',
  kind: 'create',
  fields: {'title': 'Note'},
);
final _renameNote = noteCommand(
  'rename note',
  kind: 'setFields',
  time: 3000,
  fields: {'title': 'Other'},
);
const _parkingNotice = SyncNoticeRow(
  id: 3,
  kind: 'parkedCommand',
  scopeId: 'list',
  dataType: 'shoppingList',
  recordId: 'list',
  commandKind: 'setFields',
  createdAt: 1,
);
const _parkingProblem =
    'problem Parked a sync command: shoppingList setFields (failed repeatedly)';
const _removedList = {'scopeId': 'list', 'removedByOwnAccount': true};

void main() {
  late ExchangeRecorder recorder;
  late ConcurrentChecks checks;

  setUp(() {
    recorder = ExchangeRecorder();
    checks = ConcurrentChecks(
      recorder.book,
      onRejection: (_) {},
      onSharingEffect: (_) {},
      onSharingOverlap: (_) {},
    );
  });

  DeviceSnapshot listNamed(String name) {
    final snapshot = emptySnapshot();
    addListRows(snapshot, 'list', name: name);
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
  }) => (
    name: name,
    userName: userName,
    isSignedIn: isSignedIn,
    snapshot: snapshot ?? emptySnapshot(),
    queue: queue,
    notices: notices,
    problems: problems,
    truncatedAnswerCount: 0,
    parkedCommands: recorder.book.parkedCommandsOf(name),
  );

  void noteStep(
    String deviceName, {
    bool isSignedIn = true,
    List<String> queuedCommandIds = const [],
  }) => checks.noteStep(
    deviceName,
    isSignedIn: isSignedIn,
    queuedCommandIds: queuedCommandIds,
  );

  void createList() =>
      recorder.record(deviceName: 'another device', commands: [_createList]);

  void namePersonalScope() =>
      recorder.record(deviceName: 'another device', scopes: [personalBlock()]);

  /// The answer to [deviceName] that names the list as [name].
  void receiveList(String deviceName, String name, {bool isReceived = true}) =>
      recorder.record(
        deviceName: deviceName,
        scopes: [
          listBlock('list', records: [listRecord('list', name: name)]),
        ],
        isReceived: isReceived,
      );

  group('shown state', () {
    setUp(createList);

    test('checkBatch_AnswersToAnotherDevice_DoNotCount', () {
      receiveList('device a', 'Einkauf');
      receiveList('device b', 'Markt');

      expect(
        () => checks.checkBatch([
          observed(snapshot: listNamed('Einkauf')),
          observed(name: 'device b', snapshot: listNamed('Markt')),
        ]),
        returnsNormally,
      );
      expect(
        () => checks.checkBatch([observed(snapshot: listNamed('Markt'))]),
        reports(['shown state', 'list.name', '"Markt"', '"Einkauf"']),
      );
    });

    test('checkBatch_LostAnswer_DoesNotCount', () {
      receiveList('device a', 'Einkauf');
      receiveList('device a', 'Markt', isReceived: false);

      expect(
        () => checks.checkBatch([observed(snapshot: listNamed('Einkauf'))]),
        returnsNormally,
      );
    });

    test('checkBatch_QueuedCommand_IsPartOfShownState', () {
      receiveList('device a', 'Einkauf');
      const queued = SyncCommand(
        sequence: 1,
        id: 'rename',
        kind: 'setFields',
        scopeId: 'list',
        dataType: 'shoppingList',
        recordId: 'list',
        fields: '{"name":"Markt"}',
        time: 2000,
        failedAttempts: 0,
      );

      expect(
        () => checks.checkBatch([
          observed(snapshot: listNamed('Markt'), queue: [queued]),
        ]),
        returnsNormally,
      );
    });

    test('checkBatch_SignOutWithinTheBatch_ForgetsEarlierAnswers', () {
      receiveList('device a', 'Einkauf');
      noteStep('device a', isSignedIn: false);

      expect(() => checks.checkBatch([observed()]), returnsNormally);
    });
  });

  group('parked command', () {
    setUp(() {
      createList();
      receiveList('device a', 'Einkauf');
      recorder.park(_rename);
    });

    test('checkBatch_NoticeProblemAndRevertedEffect_Passes', () {
      expect(
        () => checks.checkBatch([
          observed(
            snapshot: listNamed('Einkauf'),
            notices: [_parkingNotice],
            problems: [_parkingProblem],
          ),
        ]),
        returnsNormally,
      );
    });

    test('checkBatch_NoticeProblemAndRevertMissing_ReportsEach', () {
      expect(
        () => checks.checkBatch([observed(snapshot: listNamed('Markt'))]),
        reports([
          'shown state',
          'list.name',
          'missing parkedCommand',
          'missing problem Parked a sync command',
        ]),
      );
    });

    test('checkBatch_SecondNoticeAndProblem_ReportsEach', () {
      expect(
        () => checks.checkBatch([
          observed(
            snapshot: listNamed('Einkauf'),
            notices: [_parkingNotice, _parkingNotice],
            problems: [_parkingProblem, _parkingProblem],
          ),
        ]),
        reports(['superfluous parkedCommand', 'reported problems']),
      );
    });
  });

  test('checkBatch_AnswerFromBeforeOrAfterAListOfOneRequest_ProvesNeither', () {
    const listId = '3b1c0f7a-94d2-4c1e-8f60-5d2e7a9b4c18';
    final create = listCommand(
      'create',
      kind: 'create',
      listId: listId,
      fields: {'name': 'Einkauf'},
    );
    final delete = listCommand('delete', kind: 'delete', listId: listId);
    void answerNaming(Set<String> scopeIds) => recorder.record(
      deviceName: 'another device',
      scopes: [if (scopeIds.contains(listId)) listBlock(listId)],
      token: tokenOf({
        for (final scopeId in scopeIds) scopeId: (epoch: 1, version: 1),
      }),
    );
    recorder.record(scopes: [personalBlock(scopeId: _uuid)]);
    final begin = recorder.book.takeTick();
    answerNaming({_uuid});
    answerNaming({_uuid, listId});
    recorder.record(
      commands: [create, delete],
      span: EventSpan(begin, recorder.book.takeTick()),
    );

    expect(
      () => checks.checkBatch([observed(isSignedIn: false)]),
      returnsNormally,
    );
  });

  group('versions', () {
    void receiveVersion(int version) =>
        recorder.record(token: tokenOf({_uuid: (epoch: 1, version: version)}));

    test('noteStep_OlderStateReceived_IsReported', () {
      receiveVersion(5);
      noteStep('device a');
      receiveVersion(4);

      expect(
        () => noteStep('device a'),
        reports(['versions', 'device a', _uuid]),
      );
    });

    test('noteStep_OlderStateLost_Passes', () {
      receiveVersion(5);
      recorder.record(
        token: tokenOf({_uuid: (epoch: 1, version: 4)}),
        isReceived: false,
      );

      expect(() => noteStep('device a'), returnsNormally);
    });
  });

  group('decisions', () {
    void rejectRename({List<Json> removedScopes = const [_removedList]}) =>
        recorder.record(
          commands: [_rename],
          results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
          removedScopes: removedScopes,
        );

    test('checkBatch_NoAccessRecordedBeforeTheDeletion_IsJustified', () {
      createList();
      recorder.overlap(() {
        rejectRename();
        recorder.record(deviceName: 'device b', commands: [_deleteList]);
      });

      expect(() => checks.checkBatch([observed()]), returnsNormally);
    });

    test('checkBatch_NoAccessThatEndedBeforeTheDeletion_IsReported', () {
      createList();
      rejectRename();
      recorder.record(deviceName: 'device b', commands: [_deleteList]);

      expect(
        () => checks.checkBatch([observed()]),
        reports(['decisions', 'rename', 'noAccess without a cause']),
      );
    });

    test('checkBatch_NoAccessWithoutDeletionInTheBatch_IsReported', () {
      rejectRename();

      expect(
        () => checks.checkBatch([observed()]),
        reports(['decisions', 'rename', 'noAccess without a cause']),
      );
    });

    test('checkBatch_RejectionWithoutNotice_IsReported', () {
      createList();
      recorder.overlap(() {
        rejectRename(removedScopes: const []);
        recorder.record(deviceName: 'device b', commands: [_deleteList]);
      });

      expect(
        () => checks.checkBatch([observed()]),
        reports(['notices', 'missing', 'rejectedCommand']),
      );
    });

    test('checkBatch_CommandWithoutResult_IsReported', () {
      recorder.record(commands: [_rename], results: []);

      expect(
        () => checks.checkBatch([observed()]),
        reports(['results', 'rename', 'without a result']),
      );
    });

    const notice = SyncNoticeRow(
      id: 1,
      kind: 'rejectedCommand',
      scopeId: 'list',
      dataType: 'shoppingList',
      recordId: 'list',
      commandKind: 'setFields',
      reason: 'clockAhead',
      createdAt: 1,
    );

    void rejectRenameAhead() => recorder.record(
      commands: [_renameAhead],
      results: [resultOf(_renameAhead, 'rejected', reason: 'clockAhead')],
    );

    test('checkBatch_WrittenAndRejectedInOneBatchWithWrongClock_Passes', () {
      checks.noteClockChange('device a');
      noteStep('device a', queuedCommandIds: ['rename']);
      rejectRenameAhead();
      noteStep('device a');

      expect(
        () => checks.checkBatch([
          observed(notices: [notice]),
        ]),
        returnsNormally,
      );
    });

    test('checkBatch_AnswerFromBeforeTheClockChange_CorrectsNothing', () {
      recorder.record();
      noteStep('device a');
      checks.noteClockChange('device a');
      noteStep('device a');
      checks.checkBatch([observed()]);
      noteStep('device a', queuedCommandIds: ['rename']);
      rejectRenameAhead();

      expect(
        () => checks.checkBatch([
          observed(notices: [notice]),
        ]),
        returnsNormally,
      );
    });

    test('checkBatch_WrittenAfterAnAnswerOfTheSameBatch_IsReported', () {
      checks.noteClockChange('device a');
      recorder.record();
      noteStep('device a');
      noteStep('device a', queuedCommandIds: ['rename']);
      rejectRenameAhead();
      noteStep('device a');

      expect(
        () => checks.checkBatch([
          observed(notices: [notice]),
        ]),
        reports(['decisions', 'rename', 'clock of its device was corrected']),
      );
    });
  });

  group('clock jump', () {
    setUp(createList);

    final notice = SyncNoticeRow(
      id: 1,
      kind: 'rejectedCommand',
      scopeId: 'list',
      dataType: 'shoppingList',
      recordId: 'list',
      commandKind: 'setFields',
      reason: 'tooOld',
      createdAt: 1,
    );

    void jump() {
      recorder.book.noteClockJump();
      checks.noteClockJump();
    }

    void rejectRename() => recorder.record(
      commands: [_rename],
      results: [resultOf(_rename, 'rejected', reason: 'tooOld')],
      serverTime: 5000000,
    );

    test('checkBatch_AppliedBeforeAndRejectedAfterTheJump_Passes', () {
      recorder.record(commands: [_rename], isReceived: false);
      noteStep('device a', queuedCommandIds: ['rename']);
      jump();
      rejectRename();

      expect(
        () => checks.checkBatch([
          observed(notices: [notice]),
        ]),
        returnsNormally,
      );
    });

    test('checkBatch_QueuedBeforeAndRejectedAfterTheJump_Passes', () {
      noteStep('device a', queuedCommandIds: ['rename']);
      jump();
      rejectRename();

      expect(
        () => checks.checkBatch([
          observed(notices: [notice]),
        ]),
        returnsNormally,
      );
    });

    test('checkBatch_QueuedAndRejectedAfterTheJump_IsReported', () {
      jump();
      noteStep('device a', queuedCommandIds: ['rename']);
      rejectRename();

      expect(
        () => checks.checkBatch([
          observed(notices: [notice]),
        ]),
        reports(['decisions', 'rename', 'clock of its device was corrected']),
      );
    });

    test('noteClockJump_UnreadAnswerFromBefore_IsJudgedBeforeTheJump', () {
      noteStep('device a', queuedCommandIds: ['rename']);
      rejectRename();

      expect(jump, reports(['decisions', 'clock of its device was corrected']));
    });
  });

  group('restore', () {
    final newToken = tokenOf(const {}, databaseIdentity: 2);
    final notice = SyncNoticeRow(
      id: 1,
      kind: 'removedScope',
      scopeId: 'list',
      createdAt: 1,
    );

    void takeSnapshot() {
      recorder.book.noteServerSnapshot();
      checks.noteServerSnapshot();
    }

    void restore() {
      recorder.book.noteServerRestore();
      checks.noteServerRestore();
    }

    void loseList() => recorder.record(
      deviceName: 'device b',
      removedScopes: [
        {..._removedList, 'removedByOwnAccount': false},
      ],
      token: newToken,
    );

    void recreateList() =>
        recorder.record(commands: [_createList], token: newToken);

    void checkBatch() => checks.checkBatch([
      observed(),
      observed(name: 'device b', notices: [notice]),
    ]);

    test('checkBatch_LostListRecreatedInTheSameBatch_MayBeMissedBefore', () {
      takeSnapshot();
      recorder.record(commands: [_createList], isReceived: false);
      receiveList('device b', 'Einkauf');
      restore();
      recorder.overlap(() {
        recreateList();
        loseList();
      });

      expect(checkBatch, returnsNormally);
    });

    test('checkBatch_LostListRecreatedInAnEarlierBatch_IsReported', () {
      takeSnapshot();
      recorder.record(commands: [_createList], isReceived: false);
      restore();
      recreateList();
      checks.checkBatch([observed()]);
      loseList();

      expect(checkBatch, reports(['decisions', 'no restore lost it']));
    });

    test('noteServerRestore_UnjustlyIgnoredSinceTheSnapshot_IsReported', () {
      recorder.record(commands: [_createList]);
      takeSnapshot();
      recorder.record(
        commands: [_rename],
        results: [resultOf(_rename, 'ignored')],
      );

      expect(restore, reports(['ignored', 'rename', 'should have won']));
    });

    test('noteServerRestore_JustlyIgnoredSinceTheSnapshot_IsDone', () {
      recorder.record(commands: [_createList]);
      takeSnapshot();
      recorder.overlap(
        () => recorder
          ..record(commands: [_deleteList])
          ..record(
            deviceName: 'device b',
            commands: [_rename],
            results: [resultOf(_rename, 'ignored')],
          ),
      );
      restore();
      recorder.record(
        scopes: [
          listBlock('list', records: [listRecord('list', name: 'Einkauf')]),
        ],
        token: newToken,
      );

      expect(
        () => checks.checkEnd([observed(snapshot: listNamed('Einkauf'))]),
        returnsNormally,
      );
    });

    group('note', () {
      setUp(namePersonalScope);

      final ignoringSources = <String, void Function()>{
        'server': () => checks.noteServerWrite(
          serverWriteOf(_renameNote, 'ignored'),
          userName: defaultUserName,
        ),
        'device': () => recorder.record(
          deviceName: 'device b',
          commands: [_renameNote],
          results: [resultOf(_renameNote, 'ignored')],
          token: newToken,
        ),
      };

      void recreateNote() =>
          recorder.record(commands: [_createNote], token: newToken);

      for (final MapEntry(key: source, value: ignoreRename)
          in ignoringSources.entries) {
        test('endAccount_IgnoredOnALostNoteRecreatedInTheSameBatch_Passes, '
            'from: $source', () {
          takeSnapshot();
          recorder.record(commands: [_createNote], isReceived: false);
          restore();
          recreateNote();
          ignoreRename();

          expect(() => checks.endAccount(defaultUserName), returnsNormally);
        });

        test('endAccount_IgnoredOnALostNoteRecreatedInALaterBatch_Passes, '
            'from: $source', () {
          takeSnapshot();
          recorder.record(commands: [_createNote], isReceived: false);
          restore();
          ignoreRename();
          checks.checkBatch([]);
          recreateNote();

          expect(() => checks.endAccount(defaultUserName), returnsNormally);
        });

        test('endAccount_IgnoredOnALostNoteRecreatedInAnEarlierBatch_'
            'IsReported, from: $source', () {
          takeSnapshot();
          recorder.record(commands: [_createNote], isReceived: false);
          restore();
          recreateNote();
          checks.checkBatch([]);
          ignoreRename();

          expect(
            () => checks.endAccount(defaultUserName),
            reports(['ignored', 'rename note', 'should have won']),
          );
        });

        test('endAccount_IgnoredOnANoteOfTheSnapshot_IsReported, '
            'from: $source', () {
          recorder.record(commands: [_createNote]);
          takeSnapshot();
          restore();
          ignoreRename();

          expect(
            () => checks.endAccount(defaultUserName),
            reports(['ignored', 'rename note', 'should have won']),
          );
        });

        test('endAccount_IgnoredOnANoteWithoutRestore_IsReported, '
            'from: $source', () {
          takeSnapshot();
          recorder.record(commands: [_createNote], token: newToken);
          ignoreRename();

          expect(
            () => checks.endAccount(defaultUserName),
            reports(['ignored', 'rename note', 'should have won']),
          );
        });
      }
    });

    test('checkBatch_CommandRejectedSinceTheSnapshot_MayBeApplied', () {
      recorder.record(commands: [_createList]);
      takeSnapshot();
      recorder
        ..record(deviceName: 'device b', commands: [_deleteList])
        ..record(
          commands: [_rename],
          results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
          isReceived: false,
        );
      restore();
      recorder.record(commands: [_rename], token: newToken);

      expect(() => checks.checkBatch([observed()]), returnsNormally);
    });

    test('checkBatch_IdentityChangedWithoutRestore_IsReported', () {
      recorder
        ..record()
        ..record(token: newToken);

      expect(
        () => checks.checkBatch([observed()]),
        reports(['the identity of the database changed']),
      );
    });

    test('checkBatch_ForgottenAndBindingDecisions_AreToldApart', () {
      recorder.record(commands: [_createList], isReceived: false);
      takeSnapshot();
      recorder.record(commands: [_rename], isReceived: false);
      restore();
      recorder.record(
        commands: [_createList, _rename],
        results: [
          repeatedResultOf(_createList, 'ignored'),
          resultOf(_rename, 'ignored'),
        ],
        token: newToken,
      );

      expect(
        () => checks.checkBatch([observed()]),
        reports(['results', 'create list was applied and is now ignored']),
      );
      expect(() => checks.checkBatch([observed()]), returnsNormally);
    });
  });

  group('checkEnd', () {
    void recordList() => recorder.record(
      commands: [_createList],
      scopes: [
        listBlock('list', records: [listRecord('list', name: 'Einkauf')]),
      ],
    );

    test('checkEnd_StateOfTheAppliedChanges_Passes', () {
      recordList();

      expect(
        () => checks.checkEnd([observed(snapshot: listNamed('Einkauf'))]),
        returnsNormally,
      );
    });

    test('checkEnd_ChangeOfAnotherDeviceMissing_IsReported', () {
      recordList();
      recorder.record(deviceName: 'device b', commands: [_rename]);

      expect(
        () => checks.checkEnd([observed(snapshot: listNamed('Einkauf'))]),
        reports(['final state', 'device a', 'list.name', '"Markt"']),
      );
    });

    test('checkEnd_UnjustlyIgnoredCommand_IsReported', () {
      recordList();
      recorder.record(
        commands: [_rename],
        results: [resultOf(_rename, 'ignored')],
      );

      expect(
        () => checks.checkEnd([observed(snapshot: listNamed('Einkauf'))]),
        reports(['ignored', 'rename', 'should have won']),
      );
    });

    group('account status', () {
      DeviceSnapshot showing(AccountAccess? access) {
        final snapshot = emptySnapshot();
        addPersonalRows(snapshot, _uuid, access: access);
        return snapshot;
      }

      void receiveStatus(
        String deviceName,
        AccountAccess? access, {
        int databaseIdentity = 1,
      }) => recorder.record(
        deviceName: deviceName,
        coversAllScopes: true,
        scopes: [
          personalBlock(scopeId: _uuid, access: access, fullState: true),
        ],
        token: tokenOf({
          _uuid: (epoch: 1, version: 1),
        }, databaseIdentity: databaseIdentity),
      );

      test('checkEnd_StatusFromBeforeTheChange_IsReported', () {
        recorder.overlap(() {
          recorder.changeAccess(withoutWriting);
          receiveStatus('device a', withoutWriting);
          receiveStatus('device b', fullAccountAccess);
        });

        expect(
          () => checks.checkEnd([observed(snapshot: showing(withoutWriting))]),
          returnsNormally,
        );
        expect(
          () => checks.checkEnd([
            observed(name: 'device b', snapshot: showing(fullAccountAccess)),
          ]),
          reports(['final state', 'device b', 'mayWrite']),
        );
      });

      test('checkEnd_RightsNoDeviceLearned_AreReported', () {
        receiveStatus('device a', fullAccountAccess);
        recorder.changeAccess(withoutSharing);

        expect(
          () =>
              checks.checkEnd([observed(snapshot: showing(fullAccountAccess))]),
          reports(['final state', 'mayShare']),
        );
      });

      test('checkBatch_StatusOfNoPossibleRight_IsReported', () {
        recorder.overlap(() {
          recorder.changeAccess(withoutWriting);
          receiveStatus('device a', withoutSharing);
        });

        expect(
          () =>
              checks.checkBatch([observed(snapshot: showing(withoutSharing))]),
          reports(['account status', 'device a', '"mayShare":false']),
        );
      });

      test('checkBatch_ChangeTheAnswerKeepsSilentAbout_IsReported', () {
        receiveStatus('device a', fullAccountAccess);
        recorder
          ..changeAccess(withoutWriting)
          ..record(hasToken: true);

        expect(
          () => checks.checkBatch([
            observed(snapshot: showing(fullAccountAccess)),
          ]),
          reports(['account status', 'device a', '"mayWrite":true']),
        );
      });

      test('checkBatch_FirstAnswerWithoutStatus_IsReported', () {
        receiveStatus('device a', null);

        expect(
          () => checks.checkBatch([observed(snapshot: showing(null))]),
          reports(['account status', 'device a', 'is missing']),
        );
      });

      test('noteStep_AnswerShowsAChangeNotYetNoted_Passes', () {
        final begin = recorder.book.takeTick();
        receiveStatus('device a', withoutWriting);
        noteStep('device a');
        recorder.book.accountAccess.noteChange(
          defaultUserName,
          withoutWriting,
          span: EventSpan(begin, recorder.book.takeTick()),
        );

        expect(
          () =>
              checks.checkBatch([observed(snapshot: showing(withoutWriting))]),
          returnsNormally,
        );
      });

      group('after a restore', () {
        setUp(() {
          receiveStatus('device a', fullAccountAccess);
          recorder.book.noteServerSnapshot();
          checks.noteServerSnapshot();
          recorder.changeAccess(withoutWriting);
          recorder.book.noteServerRestore();
          checks.noteServerRestore();
        });

        test('checkEnd_RightsOfNow_Hold', () {
          receiveStatus('device a', withoutWriting, databaseIdentity: 2);

          expect(
            () =>
                checks.checkEnd([observed(snapshot: showing(withoutWriting))]),
            returnsNormally,
          );
        });

        test('checkBatch_StatusOfTheSnapshot_IsReported', () {
          receiveStatus('device a', fullAccountAccess, databaseIdentity: 2);

          expect(
            () => checks.checkBatch([
              observed(snapshot: showing(fullAccountAccess)),
            ]),
            reports(['account status', 'device a', '"mayWrite":true']),
          );
        });
      });

      test('endAccount_NextAccount_MayDoEverything', () {
        recorder.changeAccess(withoutWriting);
        receiveStatus('device a', withoutWriting);
        noteStep('device a', isSignedIn: false);
        checks.endAccount(defaultUserName);
        recorder.record(scopes: [personalBlock(scopeId: 'next scope')]);
        final next = emptySnapshot();
        addPersonalRows(next, 'next scope');

        expect(
          () => checks.checkBatch([observed(snapshot: next)]),
          returnsNormally,
        );
      });
    });

    test('checkEnd_QueuedCommand_IsReported', () {
      const queued = SyncCommand(
        sequence: 1,
        id: 'still queued',
        kind: 'delete',
        scopeId: 'list',
        dataType: 'shoppingListItem',
        recordId: 'item',
        time: 2000,
        failedAttempts: 0,
      );

      expect(
        () => checks.checkEnd([
          observed(queue: [queued]),
        ]),
        reports(['empty queue', 'still queued']),
      );
    });
  });

  group('account', () {
    test('endAccount_UnjustlyIgnoredCommand_IsReported', () {
      recorder
        ..record(commands: [_createList])
        ..record(commands: [_rename], results: [resultOf(_rename, 'ignored')]);

      expect(
        () => checks.endAccount(defaultUserName),
        reports(['ignored', 'rename', 'should have won']),
      );
    });

    void endAccount() {
      noteStep('device a', isSignedIn: false);
      checks.endAccount(defaultUserName);
    }

    void receiveOtherList() => recorder.record(
      deviceName: 'device b',
      userName: 'user 2',
      scopes: [
        listBlock('other list', records: [listRecord('other list')]),
      ],
    );

    DeviceObservation observedOther() {
      final snapshot = emptySnapshot();
      addListRows(snapshot, 'other list');
      return observed(name: 'device b', userName: 'user 2', snapshot: snapshot);
    }

    test('checkEnd_DevicesOfTwoUsers_AreComparedWithTheOwnView', () {
      recorder.record(
        commands: [_createList],
        scopes: [
          listBlock('list', records: [listRecord('list', name: 'Einkauf')]),
        ],
      );
      receiveOtherList();

      expect(
        () => checks.checkEnd([
          observed(snapshot: listNamed('Einkauf')),
          observedOther(),
        ]),
        returnsNormally,
      );
    });

    test('checkBatch_SecondListNobodyCreated_IsReported', () {
      receiveOtherList();
      recorder.record(
        deviceName: 'device b',
        userName: 'user 2',
        scopes: [
          listBlock('second list', records: [listRecord('second list')]),
        ],
      );

      expect(
        () => checks.checkBatch([observed()]),
        reports(['access', 'device b', 'unknown scope second list']),
      );
    });

    test('checkBatch_ListOfAnotherUser_IsReported', () {
      receiveList('device a', '');
      recorder.record(
        deviceName: 'device b',
        userName: 'user 2',
        scopes: [listBlock('list')],
      );

      expect(
        () => checks.checkBatch([observed(snapshot: listNamed(''))]),
        reports(['access', 'device b of user 2', 'scope list']),
      );
    });

    test('noteServerWrite_InAScopeOfAnotherUser_IsReported', () {
      namePersonalScope();
      recorder.record(commands: [_createNote]);
      checks.checkBatch([observed()]);

      expect(
        () => checks.noteServerWrite(
          serverWriteOf(_renameNote, 'applied'),
          userName: 'user 2',
        ),
        reports(['access', 'user 2', 'scope $personalScopeId']),
      );
    });

    test('endAccount_ExchangesBefore_DoNotCountForItsUser', () {
      receiveList('device a', '');
      receiveOtherList();
      endAccount();

      expect(
        () => checks.checkEnd([observed(), observedOther()]),
        returnsNormally,
      );
    });

    for (final (deviceName, userName) in [
      ('device a', 'user 1'),
      ('device b', 'user 2'),
    ]) {
      test('checkBatch_ListOfTheEndedAccountNamedTo_${userName}_'
          'IsReported', () {
        receiveList('device a', '');
        receiveOtherList();
        endAccount();
        recorder.record(
          deviceName: deviceName,
          userName: userName,
          scopes: [listBlock('list')],
        );

        expect(
          () => checks.checkBatch([observed()]),
          reports(['former account', deviceName, 'names list of']),
        );
      });
    }

    test('checkBatch_NextAccountBesideAnother_Passes', () {
      receiveList('device a', '');
      receiveOtherList();
      endAccount();
      recorder.record(scopes: [personalBlock(scopeId: 'next scope')]);
      receiveOtherList();
      final next = emptySnapshot();
      addPersonalRows(next, 'next scope');

      expect(
        () => checks
          ..checkBatch([observed(snapshot: next), observedOther()])
          ..checkEnd([observed(snapshot: next), observedOther()]),
        returnsNormally,
      );
    });
  });
}
