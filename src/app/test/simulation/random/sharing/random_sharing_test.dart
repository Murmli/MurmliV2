import 'package:flutter_test/flutter_test.dart';

import '../../recording/membership/membership_operation.dart';
import 'local_list.dart';
import 'random_sharing.dart';

const _member = (memberId: 'member', name: 'Ben');

LocalList _list({
  bool isOwned = true,
  bool isShared = true,
  bool hasOpenOffer = false,
  bool isOfferedToOwnUser = false,
}) => (
  listId: 'list',
  isOwned: isOwned,
  others: [if (isShared) _member],
  hasOpenOffer: hasOpenOffer,
  isOfferedToOwnUser: isOfferedToOwnUser,
);

const _withoutList = {
  MembershipOperationKind.join,
  MembershipOperationKind.changeDisplayName,
};

void main() {
  Set<MembershipOperationKind> possible({
    List<LocalList> lists = const [],
    bool hasInvitation = true,
    bool isOffline = false,
    int displayNameChangeCount = 1,
  }) => possibleSharingKinds(
    lists: lists,
    hasInvitation: hasInvitation,
    hasInvitationToOwnList: false,
    isOffline: isOffline,
    displayNameChangeCount: displayNameChangeCount,
  );

  RandomSharing drawn({int target = 0, int choice = 0, int fault = 0}) => (
    occurrence: 0,
    kind: 0,
    target: target,
    choice: choice,
    fault: fault,
    repetition: 0,
  );

  test('a device without a list and an invitation does nothing', () {
    final kinds = possible(hasInvitation: false, isOffline: true);

    expect(kinds, isEmpty);
    expect(pickSharingKind(17, possible: kinds), isNull);
  });

  test('the owner of a list nobody else is in can only invite', () {
    expect(possible(lists: [_list(isShared: false)]), {
      ..._withoutList,
      MembershipOperationKind.createInvitation,
    });
  });

  test('the owner of a shared list manages its members', () {
    const always = {
      ..._withoutList,
      MembershipOperationKind.createInvitation,
      MembershipOperationKind.removeMember,
      MembershipOperationKind.endSharing,
    };

    expect(possible(lists: [_list()]), {
      ...always,
      MembershipOperationKind.offerOwnership,
    });
    expect(possible(lists: [_list(hasOpenOffer: true)]), {
      ...always,
      MembershipOperationKind.withdrawOwnershipOffer,
    });
  });

  test('a member can leave and answers only an offer to them', () {
    expect(possible(lists: [_list(isOwned: false)]), {
      ..._withoutList,
      MembershipOperationKind.leave,
    });
    expect(
      possible(
        lists: [
          _list(isOwned: false, hasOpenOffer: true, isOfferedToOwnUser: true),
        ],
      ),
      {
        ..._withoutList,
        MembershipOperationKind.leave,
        MembershipOperationKind.acceptOwnershipOffer,
        MembershipOperationKind.declineOwnershipOffer,
      },
    );
  });

  test('the name changes only online and below the limit of the server', () {
    expect(
      possible(isOffline: true),
      isNot(contains(MembershipOperationKind.changeDisplayName)),
    );
    expect(
      possible(displayNameChangeCount: 4),
      isNot(contains(MembershipOperationKind.changeDisplayName)),
    );
  });

  test('a seed picks every kind and disturbs requests and rounds', () {
    final generator = RandomSharingGenerator(17);
    final drawnSharing = [
      for (var index = 0; index < 1000; index++) generator.next(),
    ];

    expect({
      for (final sharing in drawnSharing)
        pickSharingKind(
          sharing.kind,
          possible: MembershipOperationKind.values.toSet(),
        ),
    }, MembershipOperationKind.values.toSet());
    expect(
      {
        for (final sharing in drawnSharing)
          switch (pickSharingFault(sharing)) {
            (:final request, :final round) => (request != null, round != null),
          },
      },
      {(false, false), (true, false), (false, true)},
    );
  });

  test('pickInvitation takes any of the run or one of the latest', () {
    final invitations = [for (var number = 1; number <= 9; number++) number];
    Set<int> pickWith({required int choice}) => {
      for (var target = 0; target < 20; target++)
        pickInvitation(drawn(target: target, choice: choice), invitations),
    };

    expect(pickWith(choice: 0), invitations.toSet());
    expect(pickWith(choice: 1), {7, 8, 9});
    expect(pickInvitation(drawn(choice: 1), [1]), 1);
  });
}
