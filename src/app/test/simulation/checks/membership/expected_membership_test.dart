import 'package:app/app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../device/device_snapshot.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../recording/membership/membership_operation.dart';
import '../device_observation.dart';
import '../expected_state.dart';
import '../failure_matcher.dart';
import '../recorded_exchanges.dart';
import '../recorded_sharing.dart';
import '../run_checks.dart';
import 'sharing_attempt.dart';
import 'sharing_effect.dart';

final _rename = renameItem('rename');

void main() {
  late SharingRecorder recorder;
  late RunChecks checks;
  late List<SharingEffect> effects;

  void shareWithBen() {
    recorder.invite();
    recorder.join(ben);
    recorder.answerWithBoth(ben);
    recorder.answerWithBoth(anna);
  }

  DeviceSnapshot serverState(String userName) {
    final state = ExpectedState(accountAccess: recorder.book.accountAccess);
    final operations = [...recorder.book.membershipOperations];
    for (final exchange in recorder.book.exchanges) {
      while (operations.isNotEmpty &&
          operations.first.span.endedBefore(exchange.span)) {
        state.applyOperation(operations.removeAt(0));
      }
      state.apply(exchange);
    }
    operations.forEach(state.applyOperation);
    return state.snapshot(userName);
  }

  DeviceObservation observed(
    Person person, {
    DeviceSnapshot? snapshot,
    List<SyncNoticeRow> notices = const [],
  }) => observationOf(
    person,
    snapshot: snapshot ?? serverState(person.userName),
    notices: notices,
  );

  /// Checks what was recorded without looking at one of its devices.
  void judge() => checks.checkStep(
    observationOf((
      deviceName: 'another device',
      userName: 'another user',
    ), isSignedIn: false),
  );

  setUp(() {
    recorder = SharingRecorder()..begin();
    effects = [];
    checks = RunChecks(
      recorder.book,
      onRejection: (_) {},
      onSharingEffect: effects.add,
    );
  });

  test('joining shows the list to both users with the own entry of each', () {
    shareWithBen();

    judge();
    final members = serverState('user 2')['sync_members']!;
    expect(
      members.map((key, row) => MapEntry(key, (row['role'], row['isOwn']))),
      {
        'list/id of user 1': ('owner', false),
        'list/id of user 2': ('member', true),
      },
    );
  });

  test('an answer without a member who joined is reported', () {
    recorder.invite();
    recorder.join(ben);
    recorder.answerWithAnnaOnly();

    expect(judge, reports(['members of list are wrong']));
  });

  test('an own entry with the id learned for another user is reported', () {
    recorder.invite();
    recorder.join(ben);
    recorder.answerWithBoth(anna);
    recorder.answerWithList(ben, [
      entryOf('user 1', viewer: ben, role: 'owner'),
      entryOf('user 2', viewer: ben, memberId: 'other id'),
    ]);

    expect(judge, reports(['members of list are wrong']));
  });

  group('the end of a membership', () {
    test('removal demands one notice on every device that knew the list', () {
      shareWithBen();
      recorder.removeBen();
      recorder.answer(ben, removedScopes: [removed]);
      recorder.answer(tabletOfBen);

      checks
        ..checkStep(observed(ben, notices: [removalNotice]))
        ..checkStep(observed(tabletOfBen));
      expect(
        () => checks.checkStep(observed(ben)),
        reports(['missing removedScope']),
      );
    });

    test('an answer that keeps silent about the removal is reported', () {
      shareWithBen();
      recorder.removeBen();
      recorder.answer(ben);

      expect(judge, reports(['does not remove the scope list']));
    });

    test('a removal told to a device that never got the list is reported', () {
      shareWithBen();
      recorder.removeBen();
      recorder.answer(tabletOfBen, removedScopes: [removed]);

      expect(judge, reports(['which the device does not know']));
    });

    test('a removal while the user is in the list is reported', () {
      shareWithBen();
      recorder.answer(ben, removedScopes: [removed]);

      expect(judge, reports(['which its user still sees']));
    });

    test('leaving stays the own doing when the owner deletes the list', () {
      shareWithBen();
      recorder.leave();
      recorder.answer(
        anna,
        commands: [deleteList],
        removedScopes: [removedByOwnAccount],
      );
      recorder.answer(ben, removedScopes: [removedByOwnAccount]);

      checks.checkStep(observed(ben));
      expect(effects, contains(SharingEffect.deletionAfterLeaving));
    });

    test('leaving told as a removal by another account is reported', () {
      shareWithBen();
      recorder.leave();
      recorder.answer(ben, removedScopes: [removed]);

      expect(judge, reports(['although the user deleted or left it']));
    });

    test('removal after leaving and joining again demands a notice', () {
      shareWithBen();
      recorder.leave();
      recorder.join(ben);
      recorder.answerWithBoth(ben, memberIdOfBen: 'new id');
      recorder.removeBen(memberId: 'new id');
      recorder.answer(ben, removedScopes: [removed]);

      checks.checkStep(observed(ben, notices: [removalNotice]));
      expect(effects, [SharingEffect.rejoinAfterLeaving]);
    });

    test('leaving after a removal and joining again demands no notice', () {
      shareWithBen();
      recorder.removeBen();
      recorder.answerWithAnnaOnly();
      recorder.invite();
      recorder.join(ben);
      recorder.answerWithBoth(ben, memberIdOfBen: 'new id');
      recorder.leave();
      recorder.answer(ben, removedScopes: [removedByOwnAccount]);

      checks.checkStep(observed(ben));
      expect(effects, [SharingEffect.rejoinAfterRemoval]);
    });

    test('the end of sharing removes the list from the members', () {
      shareWithBen();
      recorder.operate(anna, MembershipOperationKind.endSharing);
      recorder.answerWithAnnaOnly();
      recorder.answer(ben, removedScopes: [removed]);

      checks
        ..checkStep(observed(anna))
        ..checkStep(observed(ben, notices: [removalNotice]));
    });
  });

  group('a former member', () {
    test('stays while an item names them', () {
      shareWithBen();
      recorder.answerWithBoth(ben, commands: [createItem]);
      recorder.leave();
      recorder.answerWithFormerBen();
      judge();

      recorder.answerWithAnnaOnly();
      expect(judge, reports(['members of list are wrong']));
    });

    group('whom no item names any more', () {
      setUp(() {
        shareWithBen();
        recorder.answerWithBoth(ben, commands: [createItem]);
        recorder.leave();
        recorder.answerWithFormerBen();
        recorder.answer(anna, commands: [deleteItem]);
        recorder.answerWithFormerBen();
      });

      test('stays until the server cleans up', () {
        recorder.answerWithAnnaOnly();

        expect(judge, reports(['members of list are wrong']));
      });

      test('vanishes with the cleanup after a clock jump', () {
        checks.noteClockJump();
        recorder.answerWithAnnaOnly();
        judge();

        recorder.answerWithFormerBen();
        expect(judge, reports(['members of list are wrong']));
      });

      test('does not outlast the cleanup after a clock jump', () {
        checks.noteClockJump();
        recorder.answerWithFormerBen();

        expect(judge, reports(['members of list are wrong']));
      });
    });

    test('vanishes at once without an item', () {
      shareWithBen();
      recorder.leave();
      recorder.answerWithFormerBen();

      expect(judge, reports(['members of list are wrong']));
    });

    test('vanishes at once although the list is theirs originally', () {
      shareWithBen();
      recorder.offerToBen();
      recorder.acceptOffer();
      recorder.operate(anna, MembershipOperationKind.leave);
      recorder.answerWithList(ben, [
        entryOf('user 2', viewer: ben, role: 'owner'),
      ]);

      expect(judge, returnsNormally);
    });

    for (final (description, commands, memberId, matcher) in [
      (
        'with own items',
        [createItem],
        'new id',
        reports(['members of list are wrong']),
      ),
      ('with own items', [createItem], 'id of user 2', returnsNormally),
      ('without a reference', <Json>[], 'new id', returnsNormally),
      (
        'without a reference',
        <Json>[],
        'id of user 2',
        reports(['members of list are wrong']),
      ),
    ]) {
      test('joining again $description under the $memberId', () {
        shareWithBen();
        recorder.answerWithBoth(ben, commands: commands);
        recorder.leave();
        recorder.join(ben);
        recorder.answerWithBoth(ben, memberIdOfBen: memberId);

        expect(judge, matcher);
      });
    }

    test('keeps the name a change no longer reaches', () {
      shareWithBen();
      recorder.answerWithBoth(ben, commands: [createItem]);
      recorder.leave();
      recorder.rename(ben, 'Benno');
      recorder.answerWithFormerBen();
      judge();

      recorder.answerWithFormerBen(name: 'Benno');
      expect(judge, reports(['members of list are wrong']));
    });
  });

  test('a changed name reaches the profile and the active entries', () {
    shareWithBen();
    recorder.rename(ben, 'Benno');
    recorder.answerWithList(anna, [
      entryOf('user 1', viewer: anna, role: 'owner'),
      entryOf('user 2', viewer: anna, name: 'Benno'),
    ]);
    judge();
    expect(serverState('user 2')['account_profiles']!.values.single, {
      'scopeId': 'personal scope of user 2',
      'displayName': 'Benno',
      'displayNameConfirmed': true,
    });

    recorder.answerWithBoth(anna);
    expect(judge, reports(['members of list are wrong']));
  });

  group('changedBy', () {
    void changeAndLeave() {
      shareWithBen();
      recorder.answerWithBoth(anna, commands: [createItem]);
      recorder.answerWithBoth(ben, commands: [_rename]);
      recorder.leave();
      recorder.answerWithList(anna, [
        entryOf('user 1', viewer: anna, role: 'owner'),
        entryOf('user 2', viewer: anna, state: 'former'),
      ]);
    }

    test('is the member whose command won last, also a former one', () {
      changeAndLeave();

      expect(
        serverState('user 1')['shopping_list_items']!['item']!['changedBy'],
        'id of user 2',
      );
      checks.checkStep(observed(anna));
    });

    test('is reported when the device shows another member', () {
      changeAndLeave();
      final snapshot = serverState('user 1');
      snapshot['shopping_list_items']!['item']!['changedBy'] = 'id of user 1';

      expect(
        () => checks.checkStep(observed(anna, snapshot: snapshot)),
        reports(['item.changedBy']),
      );
    });
  });

  group('ownership', () {
    List<Json> membersWithOffer({
      required Person viewer,
      required String? offeredTo,
    }) => [
      for (final userName in displayNames.keys)
        entryOf(
          userName,
          viewer: viewer,
          role: userName == 'user 1' ? 'owner' : 'member',
          ownershipOffered: userName == offeredTo,
        ),
    ];

    test('only the owner and the recipient see the offer', () {
      shareWithBen();
      recorder.join(cleo);
      recorder.offerToBen();
      for (final (viewer, offeredTo) in [
        (anna, 'user 2'),
        (ben, 'user 2'),
        (cleo, null),
      ]) {
        recorder.answerWithList(
          viewer,
          membersWithOffer(viewer: viewer, offeredTo: offeredTo),
        );
      }
      judge();

      recorder.answerWithList(
        cleo,
        membersWithOffer(viewer: cleo, offeredTo: 'user 2'),
      );
      expect(judge, reports(['ownershipOffered']));
    });

    test('a new offer replaces the open one', () {
      shareWithBen();
      recorder.join(cleo);
      recorder.answerWithList(
        anna,
        membersWithOffer(viewer: anna, offeredTo: null),
      );
      recorder.offerToBen();
      recorder.operate(
        anna,
        MembershipOperationKind.offerOwnership,
        memberId: 'id of user 3',
      );
      recorder.answerWithList(
        anna,
        membersWithOffer(viewer: anna, offeredTo: 'user 3'),
      );
      judge();

      recorder.acceptOffer();
      expect(judge, reports(['ownership-offer-not-found']));
    });

    test('an offer ends with the membership', () {
      shareWithBen();
      recorder.answerWithBoth(ben, commands: [createItem]);
      recorder.offerToBen();
      recorder.leave();
      recorder.join(ben);
      recorder.answerWithBoth(ben);

      expect(judge, returnsNormally);
    });

    group('accepted', () {
      setUp(() {
        shareWithBen();
        recorder.offerToBen();
        recorder.acceptOffer();
      });

      void answerWithSwappedRoles({
        List<Json> commands = const [],
        List<Json>? results,
      }) => recorder.answer(
        anna,
        commands: commands,
        results: results,
        scopes: [
          listBlock(
            'list',
            members: [
              entryOf('user 1', viewer: anna),
              entryOf('user 2', viewer: anna, role: 'owner'),
            ],
          ),
        ],
      );

      test('swaps the roles', () {
        answerWithSwappedRoles();
        judge();
        expect(effects, [SharingEffect.acceptedOffer]);

        recorder.answerWithBoth(anna);
        expect(judge, reports(['members of list are wrong']));
      });

      test('ends the invitations', () {
        recorder.operate(
          cleo,
          MembershipOperationKind.join,
          invitationId: 'invitation',
        );

        expect(judge, reports(['invitation-not-found']));
      });

      test('rejects a deletion of the former owner and keeps the list', () {
        answerWithSwappedRoles(
          commands: [deleteList],
          results: [resultOf(deleteList, 'rejected', reason: 'noAccess')],
        );
        judge();

        expect(serverState('user 2')['shopping_lists'], contains('list'));
        expect(effects, contains(SharingEffect.formerOwnerDeletionRejected));
      });

      test('an applied deletion of the former owner is reported', () {
        recorder.answer(
          anna,
          commands: [deleteList],
          removedScopes: [removedByOwnAccount],
        );

        expect(judge, reports(['although the user lacked the access']));
      });
    });
  });

  group('commands', () {
    test('noAccess after a removal is justified', () {
      shareWithBen();
      recorder.removeBen();
      recorder.answer(
        ben,
        commands: [_rename],
        results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
        removedScopes: [removed],
      );

      expect(judge, returnsNormally);
    });

    test('noAccess for a member is reported', () {
      shareWithBen();
      recorder.answerWithBoth(anna, commands: [createItem]);
      recorder.answer(
        ben,
        commands: [_rename],
        results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
      );

      expect(judge, reports(['without a cause']));
    });

    test('an applied command after a removal is reported', () {
      shareWithBen();
      recorder.removeBen();
      recorder.answer(ben, commands: [createItem], removedScopes: [removed]);

      expect(
        judge,
        reports(['device b of user 2 has access to the scope list']),
      );
    });

    test('an ignored command to a list deleted before is reported', () {
      shareWithBen();
      recorder.answer(
        anna,
        commands: [deleteList],
        removedScopes: [removedByOwnAccount],
      );
      recorder.answer(
        ben,
        commands: [_rename],
        results: [resultOf(_rename, 'ignored')],
        removedScopes: [removed],
      );

      expect(judge, reports(['although the user lacked the access']));
    });
  });

  group('decisions about operations', () {
    for (final (kind, person, memberId, rejection) in [
      (MembershipOperationKind.createInvitation, cleo, null, 'scope-not-found'),
      (MembershipOperationKind.createInvitation, ben, null, 'not-scope-owner'),
      (MembershipOperationKind.revokeInvitation, ben, null, 'not-scope-owner'),
      (
        MembershipOperationKind.removeMember,
        ben,
        'id of user 1',
        'not-scope-owner',
      ),
      (
        MembershipOperationKind.removeMember,
        anna,
        'id of user 3',
        'member-not-found',
      ),
      (
        MembershipOperationKind.removeMember,
        anna,
        'id of user 1',
        'member-not-found',
      ),
      (MembershipOperationKind.leave, anna, null, 'owner-cannot-leave'),
      (MembershipOperationKind.leave, cleo, null, 'scope-not-found'),
      (MembershipOperationKind.endSharing, ben, null, 'not-scope-owner'),
      (
        MembershipOperationKind.offerOwnership,
        anna,
        'id of user 1',
        'member-not-found',
      ),
      (
        MembershipOperationKind.withdrawOwnershipOffer,
        ben,
        null,
        'not-scope-owner',
      ),
      (
        MembershipOperationKind.acceptOwnershipOffer,
        ben,
        null,
        'ownership-offer-not-found',
      ),
      (
        MembershipOperationKind.declineOwnershipOffer,
        cleo,
        null,
        'scope-not-found',
      ),
    ]) {
      test('${kind.name} by ${person.userName} for $memberId demands '
          '$rejection', () {
        shareWithBen();
        recorder.operate(
          person,
          kind,
          memberId: memberId,
          rejection: rejection,
        );
        judge();

        recorder.operate(person, kind, memberId: memberId);
        expect(judge, reports([rejection]));
      });
    }

    test('a rejection without a cause is reported', () {
      shareWithBen();
      recorder.operate(
        anna,
        MembershipOperationKind.removeMember,
        memberId: 'id of user 2',
        rejection: 'member-not-found',
      );

      expect(judge, reports(['instead of applying it']));
    });

    test('an invitation of a deleted list is unknown', () {
      recorder.invite();
      recorder.answer(
        anna,
        commands: [deleteList],
        removedScopes: [removedByOwnAccount],
      );
      recorder.join(ben);

      expect(judge, reports(['invitation-not-found']));
    });

    test('an invitation to a list of a deleted account is unknown', () {
      recorder.invite();
      judge();
      checks.endAccount(anna.userName);
      recorder.join(ben);

      expect(judge, reports(['invitation-not-found']));
    });

    test('only a valid invitation counts towards the limit', () {
      for (var number = 1; number <= 10; number++) {
        recorder.invite(invitationId: 'invitation $number');
      }
      recorder.operate(
        anna,
        MembershipOperationKind.createInvitation,
        rejection: 'invitation-limit-reached',
      );
      recorder.operate(
        anna,
        MembershipOperationKind.revokeInvitation,
        invitationId: 'invitation 1',
      );
      recorder.invite(invitationId: 'invitation 11');
      judge();

      recorder.invite(invitationId: 'invitation 12');
      expect(judge, reports(['invitation-limit-reached']));
    });

    group('rights of the account', () {
      const mayNotShare = 'account-may-not-share';
      const mayNotTakeOver = 'account-may-not-take-over-ownership';

      void inviteAs(Person person, {String? rejection}) => recorder.operate(
        person,
        MembershipOperationKind.createInvitation,
        invitationId: rejection == null ? 'another invitation' : null,
        rejection: rejection,
      );

      void acceptAs(Person person, {String? operationId, String? rejection}) =>
          recorder.operate(
            person,
            MembershipOperationKind.acceptOwnershipOffer,
            operationId: operationId,
            rejection: rejection,
          );

      setUp(shareWithBen);

      test('an invitation without the right has to be rejected', () {
        recorder.changeAccess(withoutSharing);
        inviteAs(anna, rejection: mayNotShare);
        judge();

        inviteAs(anna);
        expect(judge, reports(['applied createInvitation', mayNotShare]));
      });

      test('an invitation with the right may not be rejected for it', () {
        recorder.changeAccess(withoutWriting);
        inviteAs(anna);
        judge();

        inviteAs(anna, rejection: mayNotShare);
        expect(judge, reports([mayNotShare, 'instead of applying it']));
      });

      test('a list that belongs to another user precedes the right', () {
        recorder.changeAccess(withoutSharing, userName: ben.userName);
        inviteAs(ben, rejection: 'not-scope-owner');
        judge();

        inviteAs(ben, rejection: mayNotShare);
        expect(judge, reports([mayNotShare, 'not-scope-owner']));
      });

      test('the right precedes the limit of the invitations', () {
        for (var number = 1; number <= 9; number++) {
          recorder.invite(invitationId: 'invitation $number');
        }
        recorder.changeAccess(withoutSharing);
        inviteAs(anna, rejection: mayNotShare);
        judge();

        inviteAs(anna, rejection: 'invitation-limit-reached');
        expect(judge, reports(['invitation-limit-reached', mayNotShare]));
      });

      test('a transfer without the right has to be rejected', () {
        recorder.offerToBen();
        recorder.changeAccess(withoutTakingOver, userName: ben.userName);
        acceptAs(ben, rejection: mayNotTakeOver);
        judge();

        acceptAs(ben);
        expect(
          judge,
          reports(['applied acceptOwnershipOffer', mayNotTakeOver]),
        );
      });

      test('a transfer with the right may not be rejected for it', () {
        recorder.offerToBen();
        recorder.changeAccess(withoutSharing, userName: ben.userName);

        acceptAs(ben, rejection: mayNotTakeOver);
        expect(judge, reports([mayNotTakeOver, 'instead of applying it']));
      });

      test('a missing offer precedes the right', () {
        recorder.changeAccess(withoutTakingOver, userName: ben.userName);
        acceptAs(ben, rejection: 'ownership-offer-not-found');
        judge();

        acceptAs(ben, rejection: mayNotTakeOver);
        expect(judge, reports([mayNotTakeOver, 'ownership-offer-not-found']));
      });

      test(
        'a repeated transfer keeps the decision after the right returned',
        () {
          recorder.offerToBen();
          recorder.changeAccess(withoutTakingOver, userName: ben.userName);
          acceptAs(ben, operationId: 'accept', rejection: mayNotTakeOver);
          recorder.changeAccess(fullAccountAccess, userName: ben.userName);
          acceptAs(ben, operationId: 'accept', rejection: mayNotTakeOver);
          judge();

          acceptAs(ben, operationId: 'accept');
          expect(judge, reports(['the repeated acceptOwnershipOffer']));
        },
      );
    });

    test('an invitation expires, but not for a member', () {
      shareWithBen();
      for (final (person, rejection) in [
        (ben, null),
        (cleo, 'invitation-expired'),
      ]) {
        recorder.operate(
          person,
          MembershipOperationKind.join,
          invitationId: 'invitation',
          rejection: rejection,
          serverTime: invitationExpiry,
        );
      }

      expect(judge, returnsNormally);
    });

    test('leaving ends no invitation, removing ends all', () {
      shareWithBen();
      recorder.leave();
      recorder.join(ben);
      judge();

      recorder.answerWithBoth(ben, memberIdOfBen: 'new id');
      recorder.removeBen(memberId: 'new id');
      recorder.join(ben);
      expect(judge, reports(['invitation-not-found']));
    });

    test('a repetition gets the first decision and changes nothing', () {
      shareWithBen();
      recorder.removeBen(operationId: 'removal');
      recorder.answerWithAnnaOnly();
      recorder.invite();
      recorder.join(ben);
      recorder.answerWithBoth(ben, memberIdOfBen: 'new id');
      recorder.removeBen(operationId: 'removal');
      recorder.answerWithBoth(anna, memberIdOfBen: 'new id');

      expect(judge, returnsNormally);
    });

    test('a repetition with another decision is reported', () {
      shareWithBen();
      recorder.removeBen(operationId: 'removal');
      recorder.operate(
        anna,
        MembershipOperationKind.removeMember,
        memberId: 'id of user 2',
        operationId: 'removal',
        rejection: 'member-not-found',
      );

      expect(judge, reports(['the repeated removeMember']));
    });

    test('an operation counts although its answer was lost', () {
      recorder.invite();
      recorder.recordOperation(
        MembershipOperationKind.join,
        deviceName: ben.deviceName,
        userName: ben.userName,
        invitationId: 'invitation',
        operationId: 'join',
        isReceived: false,
      );
      recorder.answerWithBoth(anna);
      recorder.operate(
        ben,
        MembershipOperationKind.join,
        invitationId: 'invitation',
        operationId: 'join',
      );
      judge();

      expect(effects, [SharingEffect.repetitionAfterLostAnswer]);
    });
  });

  group('waiting commands', () {
    void leaveWhileWaiting() => recorder.operate(
      ben,
      MembershipOperationKind.leave,
      operationId: 'leave',
      waitingCommandIds: {'rename'},
    );

    test('leaving while a command of the list waits is reported', () {
      shareWithBen();
      leaveWhileWaiting();

      expect(judge, reports(['command rename of the scope still waited']));
    });

    test('a repetition may have a later command waiting', () {
      shareWithBen();
      recorder.operate(
        ben,
        MembershipOperationKind.leave,
        operationId: 'leave',
      );
      leaveWhileWaiting();

      expect(judge, returnsNormally);
    });
  });

  test('only an open invitation has to be listed', () {
    void checkMissing({
      String invitationId = 'invitation',
      int serverTime = invitationExpiry - 1,
    }) {
      judge();
      checks.checkSharing(
        SharingAttempt(
          deviceName: anna.deviceName,
          userName: anna.userName,
          kind: MembershipOperationKind.revokeInvitation,
          outcome: SharingOutcome.invitationNotListed,
          operations: const [],
          listId: 'list',
          invitationId: invitationId,
        ),
        device: observed(anna),
        serverTime: DateTime.fromMillisecondsSinceEpoch(serverTime),
      );
    }

    shareWithBen();
    expect(checkMissing, reports(['the invitation invitation is open']));
    checkMissing(serverTime: invitationExpiry);
    checkMissing(invitationId: 'unknown');

    recorder.removeBen();
    checkMissing();
  });

  group('a clock jump', () {
    test('makes a repeated operation a new one', () {
      shareWithBen();
      recorder.removeBen(operationId: 'removal');
      recorder.answerWithAnnaOnly();
      recorder.invite();
      recorder.join(ben);
      recorder.answerWithBoth(ben, memberIdOfBen: 'new id');
      judge();
      checks.noteClockJump();

      recorder.removeBen(memberId: 'new id', operationId: 'removal');
      recorder.answerWithAnnaOnly();
      expect(judge, returnsNormally);
    });

    for (final (memberId, matcher) in [
      ('new id', returnsNormally),
      ('id of user 2', reports(['members of list are wrong'])),
    ]) {
      test('makes the cleanup remove a former member no item names, who joins '
          'again with the $memberId', () {
        shareWithBen();
        recorder.answerWithBoth(ben, commands: [createItem]);
        recorder.leave();
        recorder.answer(anna, commands: [deleteItem]);
        judge();
        checks.noteClockJump();
        recorder.join(ben);
        recorder.answerWithBoth(ben, memberIdOfBen: memberId);

        expect(judge, matcher);
      });
    }

    test('expires an invitation instead of making it unknown', () {
      recorder.invite();
      judge();
      checks.noteClockJump();
      void joinTooLate(String rejection) => recorder.operate(
        ben,
        MembershipOperationKind.join,
        invitationId: 'invitation',
        rejection: rejection,
        serverTime: invitationExpiry,
      );
      joinTooLate('invitation-expired');
      judge();

      joinTooLate('invitation-not-found');
      expect(judge, reports(['invitation-expired']));
    });
  });

  group('a restore', () {
    late Map<String, DeviceSnapshot> inSnapshot;

    void takeSnapshot() {
      judge();
      checks.noteServerSnapshot();
      inSnapshot = {
        for (final userName in displayNames.keys)
          userName: serverState(userName),
      };
    }

    void restore() {
      judge();
      effects.clear();
      checks.noteServerRestore();
    }

    DeviceObservation observedInSnapshot(
      Person person, {
      List<SyncNoticeRow> notices = const [],
    }) => observed(
      person,
      snapshot: inSnapshot[person.userName],
      notices: notices,
    );

    /// The first answer after the restore.
    void answerInFull(
      Person person, {
      List<Json>? members,
      List<Json> removedScopes = const [],
    }) => recorder.record(
      deviceName: person.deviceName,
      userName: person.userName,
      hasToken: true,
      coversAllScopes: true,
      scopes: [
        if (members != null)
          listBlock('list', members: members, fullState: true),
      ],
      removedScopes: removedScopes,
      token: tokenOf(const {}, databaseIdentity: 2),
    );

    List<Json> bothSeenBy(Person viewer) => [
      entryOf('user 1', viewer: viewer, role: 'owner'),
      entryOf('user 2', viewer: viewer),
    ];

    test('undoes a join and takes the list with a notice', () {
      recorder.invite();
      takeSnapshot();
      recorder.join(ben);
      recorder.answerWithBoth(ben);
      restore();
      expect(effects, [SharingEffect.joinUndoneByRestore]);

      answerInFull(ben, removedScopes: [removed]);
      checks.checkStep(observedInSnapshot(ben, notices: [removalNotice]));
    });

    test('takes a list without a notice from whoever had left it before', () {
      shareWithBen();
      recorder.leave();
      takeSnapshot();
      recorder.join(ben);
      recorder.answerWithBoth(ben, memberIdOfBen: 'new id');
      restore();

      answerInFull(ben, removedScopes: [removedByOwnAccount]);
      checks.checkStep(observedInSnapshot(ben));
    });

    test('has to name a list it takes even in an answer about all', () {
      recorder.invite();
      takeSnapshot();
      recorder.join(ben);
      recorder.answerWithBoth(ben);
      restore();

      answerInFull(ben);
      expect(judge, reports(['does not remove the scope list']));
    });

    test('undoes a removal and brings the list back', () {
      shareWithBen();
      takeSnapshot();
      recorder.removeBen();
      recorder.answer(ben, removedScopes: [removed]);
      restore();
      expect(effects, [SharingEffect.removalUndoneByRestore]);

      answerInFull(ben, members: bothSeenBy(ben));
      checks.checkStep(observedInSnapshot(ben, notices: [removalNotice]));
    });

    test('undoes a transfer', () {
      shareWithBen();
      recorder.offerToBen();
      takeSnapshot();
      recorder.acceptOffer();
      restore();
      expect(effects, [SharingEffect.transferUndoneByRestore]);

      recorder.operate(
        ben,
        MembershipOperationKind.createInvitation,
        rejection: 'not-scope-owner',
      );
      recorder.acceptOffer();
      expect(judge, returnsNormally);
    });

    test('undoes a change of the name in the profile and the entries', () {
      shareWithBen();
      takeSnapshot();
      recorder.rename(ben, 'Benno');
      restore();

      answerInFull(ben, members: bothSeenBy(ben));
      checks.checkStep(observedInSnapshot(ben));
    });

    test('forgets only the operations since the snapshot', () {
      shareWithBen();
      recorder.operate(
        cleo,
        MembershipOperationKind.leave,
        operationId: 'before',
        rejection: 'scope-not-found',
      );
      takeSnapshot();
      recorder.join(cleo);
      recorder.removeBen(operationId: 'since');
      restore();

      recorder.join(cleo);
      recorder.operate(
        cleo,
        MembershipOperationKind.leave,
        operationId: 'before',
        rejection: 'scope-not-found',
      );
      recorder.removeBen(operationId: 'since');
      judge();

      recorder.removeBen();
      expect(judge, reports(['member-not-found']));
    });

    test('forgets a new invitation and opens a revoked one again', () {
      recorder.invite();
      takeSnapshot();
      recorder.operate(
        anna,
        MembershipOperationKind.revokeInvitation,
        invitationId: 'invitation',
      );
      recorder.invite(invitationId: 'new invitation');
      restore();
      recorder.join(ben);
      recorder.operate(
        cleo,
        MembershipOperationKind.join,
        invitationId: 'new invitation',
        rejection: 'invitation-not-found',
      );

      expect(judge, returnsNormally);
    });
  });

  group('the deletion of an account', () {
    void endAccount(Person person) {
      judge();
      effects.clear();
      checks
        ..checkStep(observationOf(person, isSignedIn: false))
        ..endAccount(person.userName);
    }

    test('ends the lists of the owner for the members with a notice', () {
      shareWithBen();
      endAccount(anna);
      expect(effects, [SharingEffect.ownerAccountDeleted]);

      recorder.answer(
        ben,
        commands: [_rename],
        results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
        removedScopes: [removed],
      );
      checks.checkStep(
        observed(
          ben,
          snapshot: {
            ...serverState('user 2'),
            for (final table in [
              'sync_scopes',
              'sync_members',
              'shopping_lists',
            ])
              table: {
                for (final MapEntry(:key, :value) in serverState(
                  'user 2',
                )[table]!.entries)
                  if (!key.startsWith('list')) key: value,
              },
          },
          notices: [removalNotice],
        ),
      );
    });

    test('ends a list without a notice for whoever had left it before', () {
      shareWithBen();
      recorder.leave();
      endAccount(anna);
      recorder.answer(ben, removedScopes: [removed]);

      expect(judge, reports(['although the user deleted or left it']));
    });

    test('ends a list in spite of an open offer', () {
      shareWithBen();
      recorder.offerToBen();
      endAccount(anna);
      expect(effects, [
        SharingEffect.ownerAccountDeleted,
        SharingEffect.ownerAccountDeletedWithOpenOffer,
      ]);

      recorder.operate(
        ben,
        MembershipOperationKind.acceptOwnershipOffer,
        rejection: 'scope-not-found',
      );
      expect(judge, returnsNormally);
    });

    test('of the former owner leaves an accepted list', () {
      shareWithBen();
      recorder.offerToBen();
      recorder.acceptOffer();
      endAccount(anna);
      expect(effects, [
        SharingEffect.memberAccountDeleted,
        SharingEffect.formerOwnerAccountDeleted,
      ]);

      recorder.answerWithList(ben, [
        entryOf('user 2', viewer: ben, role: 'owner'),
      ]);
      expect(judge, returnsNormally);
    });

    test('leaves the items of a member and the entry they name', () {
      shareWithBen();
      recorder.answerWithBoth(ben, commands: [createItem]);
      endAccount(ben);
      expect(effects, [SharingEffect.memberAccountDeleted]);

      recorder.answerWithFormerBen();
      judge();
      recorder.answerWithAnnaOnly();
      expect(judge, reports(['members of list are wrong']));
    });

    test('removes the entry of a member no item names', () {
      shareWithBen();
      endAccount(ben);
      recorder.answerWithFormerBen();

      expect(judge, reports(['names id of user 2 of a deleted account']));
    });

    test('keeps what the member deleted in the list deleted', () {
      shareWithBen();
      recorder.answerWithBoth(ben, commands: [createItem, deleteItem]);
      endAccount(ben);
      final createAgain = itemCommand(
        'create again',
        kind: 'create',
        time: 3000,
        fields: milk,
      );
      recorder.answer(
        anna,
        commands: [createAgain],
        results: [resultOf(createAgain, 'ignored')],
      );

      expect(judge, returnsNormally);
    });

    group('lets the next account join', () {
      void joinAgain(List<Json> entriesOfBen) {
        recorder.join(ben);
        recorder.answerWithList(ben, [
          entryOf('user 1', viewer: ben, role: 'owner'),
          ...entriesOfBen,
        ]);
      }

      final former = memberEntry('id of user 2', name: 'Ben', state: 'former');
      Json ownEntry(String memberId) =>
          memberEntry(memberId, name: 'Benno', isOwn: true);

      test('with a new entry beside the former one', () {
        shareWithBen();
        recorder.answerWithBoth(ben, commands: [createItem]);
        endAccount(ben);
        joinAgain([former, ownEntry('new id')]);

        expect(judge, returnsNormally);
        expect(effects, [SharingEffect.memberAccountDeleted]);
      });

      test('but never with the entry of the deleted one', () {
        shareWithBen();
        recorder.answerWithBoth(ben, commands: [createItem]);
        endAccount(ben);
        joinAgain([ownEntry('id of user 2')]);

        expect(judge, reports(['members of list are wrong']));
      });

      test('nor with that entry after its last item is gone', () {
        shareWithBen();
        recorder.answerWithBoth(ben, commands: [createItem]);
        endAccount(ben);
        recorder.answer(anna, commands: [deleteItem]);
        recorder.answerWithAnnaOnly();
        joinAgain([ownEntry('id of user 2')]);

        expect(judge, reports(['members of list are wrong']));
      });
    });
  });

  test('a copy of the state keeps its members and invitations', () {
    shareWithBen();
    final state = ExpectedState();
    final book = recorder.book;
    book.exchanges.take(5).forEach(state.apply);
    book.membershipOperations.forEach(state.applyOperation);
    book.exchanges.skip(5).forEach(state.apply);
    final before = state.snapshot('user 1');
    final copy = ExpectedState.copyOf(state);

    recorder.offerToBen();
    recorder.removeBen();
    book.membershipOperations.skip(2).forEach(state.applyOperation);

    expect(state.snapshot('user 1'), isNot(before));
    expect(copy.snapshot('user 1'), before);
    String? rejectionIn(ExpectedState state) => state
        .viewOf(
          'user 3',
          listId: 'list',
          joinInvitationId: 'invitation',
          serverTime: 1,
        )
        .joinRejection;
    expect(rejectionIn(state), 'invitation-not-found');
    expect(rejectionIn(copy), isNull);
  });
}
