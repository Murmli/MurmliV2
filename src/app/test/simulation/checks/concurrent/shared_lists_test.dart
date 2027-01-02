import 'package:app/app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../recording/account_access/account_access_history.dart';
import '../../recording/membership/membership_operation.dart';
import '../../recording/order/event_span.dart';
import '../device_observation.dart';
import '../expected_rows.dart';
import '../failure_matcher.dart';
import '../history/sharing_overlap.dart';
import '../recorded_exchanges.dart';
import '../recorded_sharing.dart';
import 'concurrent_checks.dart';

void main() {
  late SharingRecorder recorder;
  late ConcurrentChecks checks;
  late List<SharingOverlap> overlaps;

  /// Without a look at the devices.
  void endBatch() =>
      checks.checkBatch([observationOf(cleo, isSignedIn: false)]);

  void commandOfBen(String status) {
    final command = renameItem('command of Ben');
    recorder.answer(
      ben,
      commands: [command],
      results: [
        resultOf(
          command,
          status,
          reason: status == 'rejected' ? 'noAccess' : null,
        ),
      ],
      removedScopes: [if (status == 'rejected') removed],
    );
  }

  setUp(() {
    recorder = SharingRecorder();
    overlaps = [];
    checks = ConcurrentChecks(
      recorder.book,
      onRejection: (_) {},
      onSharingEffect: (_) {},
      onSharingOverlap: overlaps.add,
    );
    recorder
      ..begin(commands: [createItem])
      ..invite();
    endBatch();
  });

  void shareWithBen() {
    recorder.join(ben);
    recorder.answerWithBoth(ben);
    recorder.answerWithBoth(tabletOfBen);
    recorder.answerWithBoth(anna);
    endBatch();
    overlaps.clear();
  }

  group('rights of the account', () {
    void inviteBesideChange({String? rejection}) {
      final begin = recorder.book.takeTick();
      recorder.changeAccess(withoutSharing);
      recorder.operate(
        anna,
        MembershipOperationKind.createInvitation,
        invitationId: rejection == null ? 'another invitation' : null,
        rejection: rejection,
        span: EventSpan(begin, recorder.book.takeTick()),
      );
    }

    void rejoinByTheOtherInvitation({String? rejection}) => recorder.operate(
      cleo,
      MembershipOperationKind.join,
      invitationId: 'another invitation',
      rejection: rejection,
    );

    test('applied invitation beside the loss of the right counts', () {
      inviteBesideChange();
      rejoinByTheOtherInvitation();

      expect(endBatch, returnsNormally);
    });

    test('rejected invitation beside the loss of the right does not count', () {
      inviteBesideChange(rejection: 'account-may-not-share');
      rejoinByTheOtherInvitation(rejection: 'invitation-not-found');

      expect(endBatch, returnsNormally);
    });

    test('rejection beside the return of the right passes', () {
      recorder.changeAccess(withoutSharing);
      final begin = recorder.book.takeTick();
      recorder.changeAccess(fullAccountAccess);
      recorder.operate(
        anna,
        MembershipOperationKind.createInvitation,
        rejection: 'account-may-not-share',
        span: EventSpan(begin, recorder.book.takeTick()),
      );

      expect(endBatch, returnsNormally);
    });

    test('invitation begun after the loss of the right is reported', () {
      recorder.changeAccess(withoutSharing);
      recorder.operate(
        anna,
        MembershipOperationKind.createInvitation,
        invitationId: 'another invitation',
      );

      expect(endBatch, reports(['account-may-not-share']));
    });

    test('a rejection for the right leaves open whether the list is there', () {
      recorder.changeAccess(withoutSharing);
      recorder.overlap(() {
        recorder.operate(
          anna,
          MembershipOperationKind.createInvitation,
          rejection: 'account-may-not-share',
        );
        recorder.answer(
          anna,
          commands: [deleteList],
          scopes: [
            personalBlock(
              scopeId: 'personal scope of user 1',
              access: withoutSharing,
            ),
          ],
          removedScopes: [removedByOwnAccount],
        );
      });

      expect(endBatch, returnsNormally);
    });
  });

  group('commands', () {
    for (final status in ['applied', 'rejected']) {
      test('${status}_WhileItsUserIsRemoved_Passes', () {
        shareWithBen();
        recorder.overlap(() {
          recorder.removeBen();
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
      recorder.removeBen();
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
      recorder.removeBen();

      expect(endBatch, reports(['command of Ben', 'noAccess without a cause']));
    });

    test('noAccess_BegunAfterTheUserJoined_IsReported', () {
      recorder.join(ben);
      commandOfBen('rejected');

      expect(endBatch, reports(['command of Ben', 'noAccess without a cause']));
    });

    test('applied_AfterNoAccessInTheSameAnswer_NeedsAnotherChange', () {
      shareWithBen();
      final commands = [renameItem('first'), renameItem('second')];
      recorder.overlap(() {
        recorder.removeBen();
        recorder.answer(
          ben,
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
      recorder.offerToBen();
      recorder.acceptOffer();
      recorder.answerWithList(anna, [
        entryOf('user 1', viewer: anna, role: roleOfAnna),
        entryOf(
          'user 2',
          viewer: anna,
          role: roleOfBen,
          ownershipOffered: isOffered,
        ),
      ]);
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
      recorder.offerToBen();
      recorder.acceptOffer();
      recorder.overlap(() {
        recorder.rename(cleo, 'Cleopatra');
        recorder.answerWithBoth(anna);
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
      recorder.removeBen(span: EventSpan(begin, recorder.book.takeTick()));
    }

    test('answers_ShowingTheOldAndThenTheNewState_Pass', () {
      answerTwiceWhileBenIsRemoved(
        () => recorder.answerWithBoth(anna),
        recorder.answerWithAnnaOnly,
      );

      expect(endBatch, returnsNormally);
    });

    test('answers_ShowingTheNewAndThenTheOldState_AreReported', () {
      answerTwiceWhileBenIsRemoved(
        recorder.answerWithAnnaOnly,
        () => recorder.answerWithBoth(anna),
      );

      expect(endBatch, reports(['members']));
    });

    test('answer_DuringARename_ShowsEitherName', () {
      recorder.overlap(() {
        recorder.rename(ben, 'Benno');
        recorder.answerWithBoth(anna);
        recorder.answerWithList(anna, [
          entryOf('user 1', viewer: anna, role: 'owner'),
          entryOf('user 2', viewer: anna, name: 'Benno'),
        ]);
      });

      expect(endBatch, returnsNormally);
    });

    test('answer_BegunAfterARename_WithTheOldName_IsReported', () {
      recorder.rename(ben, 'Benno');
      recorder.answerWithBoth(anna);

      expect(endBatch, reports(['members', 'Benno']));
    });
  });

  group('deleted list', () {
    setUp(() {
      shareWithBen();
      recorder.offerToBen();
      endBatch();
      overlaps.clear();
    });

    void answerDeletion(String status) => recorder.answer(
      anna,
      commands: [deleteList],
      results: [
        resultOf(
          deleteList,
          status,
          reason: status == 'rejected' ? 'noAccess' : null,
        ),
      ],
      removedScopes: [if (status == 'applied') removedByOwnAccount],
    );

    for (final (status, rejection) in [
      ('applied', 'scope-not-found'),
      ('rejected', null),
    ]) {
      test('${status}_BesideATransferWithTheRejection_${rejection}_'
          'Passes', () {
        recorder.overlap(() {
          recorder.acceptOffer(rejection: rejection);
          answerDeletion(status);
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
        recorder.acceptOffer();
        answerDeletion('applied');
      });

      expect(endBatch, reports(['access', 'deletion']));
    });

    test('rejected_BesideATransferThatMissedTheList_IsReported', () {
      recorder.overlap(() {
        recorder.acceptOffer(rejection: 'scope-not-found');
        answerDeletion('rejected');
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
        recorder.removeBen(rejection: 'scope-not-found');
        recorder.invite();
        answerDeletion('applied');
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
        recorder.removeBen();
        recorder.operate(
          anna,
          MembershipOperationKind.endSharing,
          rejection: 'scope-not-found',
        );
        answerDeletion('applied');
      });

      expect(endBatch, returnsNormally);
    });
  });

  group('former entry', () {
    setUp(shareWithBen);

    test('answers_AfterAnAppliedChange_KeepTheEntry', () {
      recorder.overlap(() {
        recorder.removeBen();
        commandOfBen('applied');
      });
      recorder.answerWithFormerBen();

      expect(endBatch, returnsNormally);
    });

    test('answers_ThatDisagreeAboutTheEntry_AreReported', () {
      final replacing = renameItem('change of Anna', time: 4000);
      recorder.overlap(() {
        recorder.removeBen();
        commandOfBen('applied');
        recorder.answer(anna, commands: [replacing]);
      });
      recorder.answerWithAnnaOnly();
      recorder.answerWithFormerBen();

      expect(endBatch, reports(['members']));
    });

    group('if only an open order may keep it', () {
      setUp(() {
        final create = {...createItem, 'id': 'c', 'recordId': 'item of Ben'};
        recorder.answer(ben, commands: [create]);
        recorder.overlap(() {
          commandOfBen('applied');
          recorder.answer(anna, commands: [renameItem('change of Anna')]);
        });
        recorder.leave();
        recorder.answerWithFormerBen();
        recorder.answer(
          anna,
          commands: [
            {...deleteItem, 'recordId': 'item of Ben'},
          ],
        );
        endBatch();
      });

      for (final (event, take) in [
        ('AccountDeletion', () => checks.endAccount(ben.userName)),
        ('ClockJump', () => checks.noteClockJump()),
      ]) {
        for (final (description, answerNext) in [
          ('Without', () => recorder.answerWithAnnaOnly()),
          ('With', () => recorder.answerWithFormerBen()),
        ]) {
          test('answer_${description}TheEntryAfterThe${event}_Passes', () {
            take();
            answerNext();

            expect(endBatch, returnsNormally);
          });
        }
      }

      test('answers_ThatDisagreeAfterTheAccountDeletion_AreReported', () {
        checks.endAccount(ben.userName);
        recorder.answerWithAnnaOnly();
        recorder.answerWithFormerBen();

        expect(endBatch, reports(['members']));
      });
    });

    group('of a member who joined again', () {
      setUp(() {
        recorder.overlap(() {
          recorder.leave();
          commandOfBen('applied');
        });
        recorder.join(ben);
      });

      void answerWithBen(String memberId, {bool ownershipOffered = false}) =>
          recorder.answerWithList(anna, [
            entryOf('user 1', viewer: anna, role: 'owner'),
            entryOf(
              'user 2',
              viewer: anna,
              memberId: memberId,
              ownershipOffered: ownershipOffered,
            ),
          ]);

      test('removeMember_Applied_ProvesTheFormerId', () {
        recorder.removeBen();
        recorder.answerWithFormerBen();
        endBatch();

        recorder.answerWithAnnaOnly();
        expect(endBatch, reports(['members']));
      });

      test('offerOwnership_Applied_ProvesTheFormerId', () {
        recorder.offerToBen();
        answerWithBen('id of user 2', ownershipOffered: true);
        endBatch();

        answerWithBen('new id', ownershipOffered: true);
        expect(endBatch, reports(['members']));
      });

      for (final (kind, target) in [
        (
          MembershipOperationKind.removeMember,
          (String? rejection) => recorder.removeBen(rejection: rejection),
        ),
        (
          MembershipOperationKind.offerOwnership,
          (String? rejection) => recorder.offerToBen(rejection: rejection),
        ),
      ]) {
        test('${kind.name}_MemberNotFound_ProvesANewId', () {
          target('member-not-found');
          endBatch();

          answerWithBen('id of user 2');
          expect(endBatch, reports(['members']));
        });

        test('${kind.name}_MemberNotFound_AllowsANewId', () {
          target('member-not-found');
          answerWithBen('new id');

          expect(endBatch, returnsNormally);
        });

        test('${kind.name}_AppliedAfterMemberNotFound_IsReported', () {
          target('member-not-found');
          target(null);

          expect(endBatch, reports([kind.name, 'member-not-found']));
        });
      }
    });
  });

  group('removal', () {
    setUp(shareWithBen);

    void lose() =>
        recorder.answer(ben, hasToken: true, removedScopes: [removed]);

    DeviceObservation observedBen({List<SyncNoticeRow> notices = const []}) {
      const scopeId = 'personal scope of user 2';
      final snapshot = emptySnapshot();
      addPersonalRows(snapshot, scopeId);
      snapshot['account_profiles']![scopeId] = {
        'scopeId': scopeId,
        'displayName': 'Ben',
        'displayNameConfirmed': false,
      };
      return observationOf(ben, snapshot: snapshot, notices: notices);
    }

    test('checkBatch_NoticeOfAnOverlappingRemoval_IsDemanded', () {
      recorder.overlap(() {
        recorder.removeBen();
        lose();
      });

      expect(
        () => checks.checkBatch([observedBen()]),
        reports(['notices', 'missing removedScope']),
      );
    });

    test('checkBatch_NoticeOfAnOverlappingRemoval_Passes', () {
      recorder.overlap(() {
        recorder.removeBen();
        lose();
      });

      expect(
        () => checks.checkBatch([
          observedBen(notices: [removalNotice]),
        ]),
        returnsNormally,
      );
    });

    test('answer_WithoutTheListWhileItsUserIsRemoved_HasToRemoveIt', () {
      recorder.removeBen();
      recorder.answer(ben, hasToken: true);

      expect(endBatch, reports(['the answer does not remove the scope list']));
    });

    test('answer_RemovingTheListBeforeTheRemoval_IsReported', () {
      lose();
      recorder.removeBen();

      expect(
        endBatch,
        reports(['removes the scope list, which its user still sees']),
      );
    });

    test('answer_RemovedByTheWrongAccount_IsReported', () {
      recorder.overlap(() {
        recorder.removeBen();
        recorder.answer(
          ben,
          hasToken: true,
          removedScopes: [removedByOwnAccount],
        );
      });

      expect(endBatch, reports(['removed by the own account']));
    });
  });

  test('checkEnd_DevicesOfTwoUsersNamingDifferentLastWriters_IsReported', () {
    shareWithBen();
    recorder.overlap(() {
      recorder.answer(anna, commands: [renameItem('change of Anna')]);
      commandOfBen('applied');
    });
    endBatch();
    DeviceObservation showing(Person person, String changedBy) => observationOf(
      person,
      snapshot: emptySnapshot()
        ..['shopping_list_items']!['item'] = {'changedBy': changedBy},
    );

    expect(
      () => checks.checkEnd([
        showing(anna, 'id of user 1'),
        showing(ben, 'id of user 2'),
      ]),
      reports(['item differs between device a', 'and device b']),
    );
  });
}
