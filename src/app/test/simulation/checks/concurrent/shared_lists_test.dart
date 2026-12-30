import 'package:app/app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../recording/membership/membership_operation.dart';
import '../../recording/order/event_span.dart';
import '../device_observation.dart';
import '../expected_rows.dart';
import '../history/sharing_overlap.dart';
import '../recorded_exchanges.dart';
import 'concurrent_checks.dart';

typedef _Person = ({String deviceName, String userName});

const _anna = (deviceName: 'device a', userName: 'user 1');
const _ben = (deviceName: 'device b', userName: 'user 2');
const _tabletOfBen = (deviceName: 'device c', userName: 'user 2');
const _cleo = (deviceName: 'device d', userName: 'user 3');
const _names = {'user 1': 'Anna', 'user 2': 'Ben', 'user 3': 'Cleo'};

const _milk = {
  'name': 'Milch',
  'quantity': null,
  'unit': null,
  'category': 'dairy',
  'language': 'de',
};
final _createItem = itemCommand('create item', kind: 'create', fields: _milk);
final _deleteItem = itemCommand('delete item', kind: 'delete');
final _deleteList = listCommand('delete list', kind: 'delete');
const _removed = {'scopeId': 'list', 'removedByOwnAccount': false};

const _removalNotice = SyncNoticeRow(
  id: 1,
  kind: 'removedScope',
  scopeId: 'list',
  createdAt: 1,
);

Json _renameItem(String id, {int time = 3000, String name = 'Sojamilch'}) =>
    itemCommand(id, kind: 'setFields', time: time, fields: {'name': name});

void main() {
  late ExchangeRecorder recorder;
  late ConcurrentChecks checks;
  late List<SharingOverlap> overlaps;

  void answer(
    _Person person, {
    bool hasToken = false,
    List<Json> commands = const [],
    List<Json>? results,
    List<Json> scopes = const [],
    List<Json> removedScopes = const [],
  }) => recorder.record(
    deviceName: person.deviceName,
    userName: person.userName,
    hasToken: hasToken,
    commands: commands,
    results: results,
    scopes: scopes,
    removedScopes: removedScopes,
  );

  void operate(
    _Person person,
    MembershipOperationKind kind, {
    String? memberId,
    String? rejection,
    EventSpan? span,
  }) => recorder.recordOperation(
    kind,
    deviceName: person.deviceName,
    userName: person.userName,
    invitationId: switch (kind) {
      MembershipOperationKind.createInvitation ||
      MembershipOperationKind.join => 'invitation',
      _ => null,
    },
    expiresAt: 1000,
    memberId: memberId,
    rejection: rejection,
    span: span,
  );

  Json entryOf(
    String userName, {
    required _Person viewer,
    String? name,
    String role = 'member',
    String state = 'active',
    bool ownershipOffered = false,
  }) => memberEntry(
    'id of $userName',
    name: name ?? _names[userName]!,
    role: role,
    state: state,
    isOwn: userName == viewer.userName,
    ownershipOffered: ownershipOffered,
  );

  void answerWith(
    _Person viewer,
    List<Json> others, {
    String role = 'member',
    List<Json> commands = const [],
    List<Json>? results,
  }) => answer(
    viewer,
    commands: commands,
    results: results,
    scopes: [
      listBlock(
        'list',
        members: [
          entryOf(viewer.userName, viewer: viewer, role: role),
          ...others,
        ],
      ),
    ],
  );

  void answerWithBoth(_Person viewer, {List<Json> commands = const []}) =>
      viewer == _anna
      ? answerWith(
          _anna,
          [entryOf('user 2', viewer: _anna)],
          role: 'owner',
          commands: commands,
        )
      : answerWith(viewer, [
          entryOf('user 1', viewer: viewer, role: 'owner'),
        ], commands: commands);

  void answerWithAnnaOnly() => answerWith(_anna, [], role: 'owner');

  void join(_Person person) => operate(person, MembershipOperationKind.join);

  void removeBen({String? rejection, EventSpan? span}) => operate(
    _anna,
    MembershipOperationKind.removeMember,
    memberId: 'id of user 2',
    rejection: rejection,
    span: span,
  );

  void offerToBen({String? rejection}) => operate(
    _anna,
    MembershipOperationKind.offerOwnership,
    memberId: 'id of user 2',
    rejection: rejection,
  );

  void acceptOffer({String? rejection}) => operate(
    _ben,
    MembershipOperationKind.acceptOwnershipOffer,
    rejection: rejection,
  );

  void rename(_Person person, String displayName) => recorder.recordOperation(
    MembershipOperationKind.changeDisplayName,
    deviceName: person.deviceName,
    userName: person.userName,
    scopeId: null,
    displayName: displayName,
  );

  DeviceObservation unobserved(_Person person) => (
    name: person.deviceName,
    userName: person.userName,
    isSignedIn: false,
    snapshot: emptySnapshot(),
    queue: const [],
    notices: const [],
    problems: const [],
    truncatedAnswerCount: 0,
    parkedCommands: const [],
  );

  /// Without a look at the devices.
  void endBatch() => checks.checkBatch([unobserved(_cleo)]);

  Matcher reports(List<String> texts) => throwsA(
    isA<TestFailure>().having(
      (failure) => failure.message,
      'message',
      allOf([for (final text in texts) contains(text)]),
    ),
  );

  void commandOfBen(String status) {
    final command = _renameItem('command of Ben');
    answer(
      _ben,
      commands: [command],
      results: [
        resultOf(
          command,
          status,
          reason: status == 'rejected' ? 'noAccess' : null,
        ),
      ],
      removedScopes: [if (status == 'rejected') _removed],
    );
  }

  setUp(() {
    recorder = ExchangeRecorder();
    overlaps = [];
    checks = ConcurrentChecks(
      recorder.book,
      onRejection: (_) {},
      onSharingEffect: (_) {},
      onSharingOverlap: overlaps.add,
    );
    for (final person in [_anna, _ben, _tabletOfBen, _cleo]) {
      final scopeId = 'personal scope of ${person.userName}';
      answer(
        person,
        scopes: [
          personalBlock(
            scopeId: scopeId,
            records: [
              profileRecord(
                recordId: scopeId,
                displayName: _names[person.userName]!,
              ),
            ],
          ),
        ],
      );
    }
    answerWith(
      _anna,
      [],
      role: 'owner',
      commands: [
        listCommand('create list', kind: 'create', fields: {'name': 'Einkauf'}),
        _createItem,
      ],
    );
    operate(_anna, MembershipOperationKind.createInvitation);
    endBatch();
  });

  void shareWithBen() {
    join(_ben);
    answerWithBoth(_ben);
    answerWithBoth(_tabletOfBen);
    answerWithBoth(_anna);
    endBatch();
    overlaps.clear();
  }

  group('commands', () {
    for (final status in ['applied', 'rejected']) {
      test('${status}_WhileItsUserIsRemoved_Passes', () {
        shareWithBen();
        recorder.overlap(() {
          removeBen();
          commandOfBen(status);
        });

        expect(endBatch, returnsNormally);
        expect(overlaps, [
          SharingOverlap.operationBesideExchange,
          SharingOverlap.resultByOpenOrder,
        ]);
      });
    }

    test('applied_BegunAfterTheRemovalOfItsUser_IsReported', () {
      shareWithBen();
      removeBen();
      commandOfBen('applied');

      expect(
        endBatch,
        reports(['command of Ben', 'although the user lacked the access']),
      );
      expect(overlaps, isEmpty);
    });

    test('noAccess_EndedBeforeTheRemovalOfItsUser_IsReported', () {
      shareWithBen();
      commandOfBen('rejected');
      removeBen();

      expect(endBatch, reports(['command of Ben', 'noAccess without a cause']));
    });

    test('noAccess_BegunAfterTheUserJoined_IsReported', () {
      join(_ben);
      commandOfBen('rejected');

      expect(endBatch, reports(['command of Ben', 'noAccess without a cause']));
    });

    test('applied_AfterNoAccessInTheSameAnswer_NeedsAnotherChange', () {
      shareWithBen();
      final commands = [_renameItem('first'), _renameItem('second')];
      recorder.overlap(() {
        removeBen();
        answer(
          _ben,
          commands: commands,
          results: [
            resultOf(commands.first, 'rejected', reason: 'noAccess'),
            resultOf(commands.last, 'applied'),
          ],
        );
      });

      expect(endBatch, reports(['command second', 'lacked the access']));
    });
  });

  group('member list', () {
    setUp(shareWithBen);

    /// The window has the states without an offer, with the offer to Ben and
    /// with Ben as the owner.
    void answerDuringTransfer({
      required String roleOfAnna,
      required String roleOfBen,
      bool isOffered = false,
    }) => recorder.overlap(() {
      offerToBen();
      acceptOffer();
      answerWith(_anna, [
        entryOf(
          'user 2',
          viewer: _anna,
          role: roleOfBen,
          ownershipOffered: isOffered,
        ),
      ], role: roleOfAnna);
    });

    for (final (state, roleOfAnna, roleOfBen, isOffered) in [
      ('Before', 'owner', 'member', false),
      ('WithTheOffer', 'owner', 'member', true),
      ('After', 'member', 'owner', false),
    ]) {
      test('answer_${state}OfAnOverlappingTransfer_Passes', () {
        answerDuringTransfer(
          roleOfAnna: roleOfAnna,
          roleOfBen: roleOfBen,
          isOffered: isOffered,
        );

        expect(endBatch, returnsNormally);
      });
    }

    for (final role in ['owner', 'member']) {
      test('answer_MixingTwoStates_BothWithRole_${role}_IsReported', () {
        answerDuringTransfer(roleOfAnna: role, roleOfBen: role);

        expect(endBatch, reports(['members']));
      });
    }

    test('answer_StateFromBeforeTheWindow_IsReported', () {
      offerToBen();
      acceptOffer();
      recorder.overlap(() {
        rename(_cleo, 'Cleopatra');
        answerWithBoth(_anna);
      });

      expect(endBatch, reports(['members']));
    });

    /// The two answers follow one another, but both overlap the removal.
    void answerTwiceWhileBenIsRemoved(
      void Function() answerFirst,
      void Function() answerSecond,
    ) {
      final begin = recorder.book.takeTick();
      answerFirst();
      answerSecond();
      removeBen(span: EventSpan(begin, recorder.book.takeTick()));
    }

    test('answers_ShowingTheOldAndThenTheNewState_Pass', () {
      answerTwiceWhileBenIsRemoved(
        () => answerWithBoth(_anna),
        answerWithAnnaOnly,
      );

      expect(endBatch, returnsNormally);
    });

    test('answers_ShowingTheNewAndThenTheOldState_AreReported', () {
      answerTwiceWhileBenIsRemoved(
        answerWithAnnaOnly,
        () => answerWithBoth(_anna),
      );

      expect(endBatch, reports(['members']));
    });

    test('answer_DuringARename_ShowsEitherName', () {
      recorder.overlap(() {
        rename(_ben, 'Benno');
        answerWithBoth(_anna);
        answerWith(_anna, [
          entryOf('user 2', viewer: _anna, name: 'Benno'),
        ], role: 'owner');
      });

      expect(endBatch, returnsNormally);
    });

    test('answer_BegunAfterARename_WithTheOldName_IsReported', () {
      rename(_ben, 'Benno');
      answerWithBoth(_anna);

      expect(endBatch, reports(['members', 'Benno']));
    });
  });

  group('deleted list', () {
    setUp(() {
      shareWithBen();
      offerToBen();
      endBatch();
      overlaps.clear();
    });

    void deleteList(String status) => answer(
      _anna,
      commands: [_deleteList],
      results: [
        resultOf(
          _deleteList,
          status,
          reason: status == 'rejected' ? 'noAccess' : null,
        ),
      ],
      removedScopes: [
        if (status == 'applied') {..._removed, 'removedByOwnAccount': true},
      ],
    );

    for (final (status, rejection) in [
      ('applied', 'scope-not-found'),
      ('rejected', null),
    ]) {
      test('${status}_BesideATransferWithTheRejection_${rejection}_'
          'Passes', () {
        recorder.overlap(() {
          acceptOffer(rejection: rejection);
          deleteList(status);
        });

        expect(endBatch, returnsNormally);
        expect(
          overlaps.contains(SharingOverlap.listDeletionBesideOperation),
          status == 'applied',
        );
      });
    }

    test('applied_BesideAnAppliedTransfer_IsReported', () {
      recorder.overlap(() {
        acceptOffer();
        deleteList('applied');
      });

      expect(endBatch, reports(['access', 'deletion']));
    });

    test('rejected_BesideATransferThatMissedTheList_IsReported', () {
      recorder.overlap(() {
        acceptOffer(rejection: 'scope-not-found');
        deleteList('rejected');
      });

      expect(
        endBatch,
        reports([
          'operations',
          'acceptOwnershipOffer',
          'with scope-not-found instead of applying it',
        ]),
      );
    });

    test('operations_AppliedAfterOneMissedTheList_AreReported', () {
      recorder.overlap(() {
        removeBen(rejection: 'scope-not-found');
        operate(_anna, MembershipOperationKind.createInvitation);
        deleteList('applied');
      });

      expect(
        endBatch,
        reports([
          'operations',
          'createInvitation',
          'instead of rejecting it with scope-not-found',
        ]),
      );
    });

    test('operations_AppliedBeforeOneMissedTheList_Pass', () {
      recorder.overlap(() {
        removeBen();
        operate(
          _anna,
          MembershipOperationKind.endSharing,
          rejection: 'scope-not-found',
        );
        deleteList('applied');
      });

      expect(endBatch, returnsNormally);
    });
  });

  group('former entry', () {
    setUp(shareWithBen);

    /// Whether the entry of Ben stays depends on whether his change came first.
    void removeBenBesideHisChange() {
      recorder.overlap(() {
        removeBen();
        commandOfBen('applied');
      });
    }

    void answerWithFormerBen() => answerWith(_anna, [
      entryOf('user 2', viewer: _anna, state: 'former'),
    ], role: 'owner');

    test('answers_AfterAnAppliedChange_KeepTheEntry', () {
      removeBenBesideHisChange();
      answerWithFormerBen();

      expect(endBatch, returnsNormally);
    });

    test('answers_ThatDisagreeAboutTheEntry_AreReported', () {
      final replacing = _renameItem('change of Anna', time: 4000);
      recorder.overlap(() {
        removeBen();
        commandOfBen('applied');
        answer(_anna, commands: [replacing]);
      });
      answerWithAnnaOnly();
      answerWithFormerBen();

      expect(endBatch, reports(['members']));
    });

    group('if only an open order may keep it', () {
      setUp(() {
        final create = {..._createItem, 'id': 'c', 'recordId': 'item of Ben'};
        answer(_ben, commands: [create]);
        recorder.overlap(() {
          commandOfBen('applied');
          answer(_anna, commands: [_renameItem('change of Anna')]);
        });
        operate(_ben, MembershipOperationKind.leave);
        answerWithFormerBen();
        answer(
          _anna,
          commands: [
            {..._deleteItem, 'recordId': 'item of Ben'},
          ],
        );
        endBatch();
      });

      for (final (event, take) in [
        ('AccountDeletion', () => checks.endAccount(_ben.userName)),
        ('ClockJump', () => checks.noteClockJump()),
      ]) {
        for (final (description, answerNext) in [
          ('Without', answerWithAnnaOnly),
          ('With', answerWithFormerBen),
        ]) {
          test('answer_${description}TheEntryAfterThe${event}_Passes', () {
            take();
            answerNext();

            expect(endBatch, returnsNormally);
          });
        }
      }

      test('answers_ThatDisagreeAfterTheAccountDeletion_AreReported', () {
        checks.endAccount(_ben.userName);
        answerWithAnnaOnly();
        answerWithFormerBen();

        expect(endBatch, reports(['members']));
      });
    });

    group('of a member who joined again', () {
      setUp(() {
        recorder.overlap(() {
          operate(_ben, MembershipOperationKind.leave);
          commandOfBen('applied');
        });
        join(_ben);
      });

      void answerWithBen(String memberId, {bool ownershipOffered = false}) =>
          answerWith(_anna, [
            memberEntry(
              memberId,
              name: 'Ben',
              ownershipOffered: ownershipOffered,
            ),
          ], role: 'owner');

      test('removeMember_Applied_ProvesTheFormerId', () {
        removeBen();
        answerWithFormerBen();
        endBatch();

        answerWithAnnaOnly();
        expect(endBatch, reports(['members']));
      });

      test('offerOwnership_Applied_ProvesTheFormerId', () {
        offerToBen();
        answerWithBen('id of user 2', ownershipOffered: true);
        endBatch();

        answerWithBen('new id', ownershipOffered: true);
        expect(endBatch, reports(['members']));
      });

      for (final (kind, target) in [
        (MembershipOperationKind.removeMember, removeBen),
        (MembershipOperationKind.offerOwnership, offerToBen),
      ]) {
        test('${kind.name}_MemberNotFound_ProvesANewId', () {
          target(rejection: 'member-not-found');
          endBatch();

          answerWithBen('id of user 2');
          expect(endBatch, reports(['members']));
        });

        test('${kind.name}_MemberNotFound_AllowsANewId', () {
          target(rejection: 'member-not-found');
          answerWithBen('new id');

          expect(endBatch, returnsNormally);
        });

        test('${kind.name}_AppliedAfterMemberNotFound_IsReported', () {
          target(rejection: 'member-not-found');
          target();

          expect(endBatch, reports([kind.name, 'member-not-found']));
        });
      }
    });
  });

  group('removal', () {
    setUp(shareWithBen);

    void lose() => answer(_ben, hasToken: true, removedScopes: [_removed]);

    DeviceObservation observedBen({required List<SyncNoticeRow> notices}) => (
      name: _ben.deviceName,
      userName: _ben.userName,
      isSignedIn: true,
      snapshot: emptySnapshot()
        ..['sync_scopes']!['personal scope of user 2'] = {
          'scopeId': 'personal scope of user 2',
          'kind': 'personal',
        }
        ..['account_profiles']!['personal scope of user 2'] = {
          'scopeId': 'personal scope of user 2',
          'displayName': 'Ben',
          'displayNameConfirmed': false,
        },
      queue: const [],
      notices: notices,
      problems: const [],
      truncatedAnswerCount: 0,
      parkedCommands: const [],
    );

    test('checkBatch_NoticeOfAnOverlappingRemoval_IsDemanded', () {
      recorder.overlap(() {
        removeBen();
        lose();
      });

      expect(
        () => checks.checkBatch([observedBen(notices: [])]),
        reports(['notices', 'missing removedScope']),
      );
    });

    test('checkBatch_NoticeOfAnOverlappingRemoval_Passes', () {
      recorder.overlap(() {
        removeBen();
        lose();
      });

      expect(
        () => checks.checkBatch([
          observedBen(notices: [_removalNotice]),
        ]),
        returnsNormally,
      );
    });

    test('answer_WithoutTheListWhileItsUserIsRemoved_HasToRemoveIt', () {
      removeBen();
      answer(_ben, hasToken: true);

      expect(endBatch, reports(['the answer does not remove the scope list']));
    });

    test('answer_RemovingTheListBeforeTheRemoval_IsReported', () {
      lose();
      removeBen();

      expect(
        endBatch,
        reports(['removes the scope list, which its user still sees']),
      );
    });

    test('answer_RemovedByTheWrongAccount_IsReported', () {
      recorder.overlap(() {
        removeBen();
        answer(
          _ben,
          hasToken: true,
          removedScopes: [
            {..._removed, 'removedByOwnAccount': true},
          ],
        );
      });

      expect(endBatch, reports(['removed by the own account']));
    });
  });

  test('checkEnd_DevicesOfTwoUsersNamingDifferentLastWriters_IsReported', () {
    shareWithBen();
    recorder.overlap(() {
      answer(_anna, commands: [_renameItem('change of Anna')]);
      commandOfBen('applied');
    });
    endBatch();
    DeviceObservation showing(_Person person, String changedBy) => (
      name: person.deviceName,
      userName: person.userName,
      isSignedIn: true,
      snapshot: emptySnapshot()
        ..['shopping_list_items']!['item'] = {'changedBy': changedBy},
      queue: const [],
      notices: const [],
      problems: const [],
      truncatedAnswerCount: 0,
      parkedCommands: const [],
    );

    expect(
      () => checks.checkEnd([
        showing(_anna, 'id of user 1'),
        showing(_ben, 'id of user 2'),
      ]),
      reports(['item differs between device a', 'and device b']),
    );
  });
}
