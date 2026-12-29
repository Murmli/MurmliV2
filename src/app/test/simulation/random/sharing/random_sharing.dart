import 'dart:math';

import '../../../../tool/sync_simulation/arguments.dart';
import '../../environment/network_fault.dart';
import '../../environment/sharing/sharing_gate.dart';
import '../../recording/membership/membership_operation.dart';
import '../disturbances/random_fault.dart';
import '../random_step.dart';
import 'local_list.dart';

const _stepsPerSharingBlock = 5;
const _sharingStepsPerBlock = 2;

/// Including the name every user confirms at the start. The server allows five
/// changes for each account and day.
const _maxDisplayNameChanges = 4;

const _recentInvitationCount = 3;

/// Offers and lists of others are rare, hence the high weights.
const _weights = {
  MembershipOperationKind.createInvitation: 4,
  MembershipOperationKind.revokeInvitation: 1,
  MembershipOperationKind.join: 8,
  MembershipOperationKind.removeMember: 2,
  MembershipOperationKind.leave: 2,
  MembershipOperationKind.endSharing: 1,
  MembershipOperationKind.offerOwnership: 6,
  MembershipOperationKind.withdrawOwnershipOffer: 2,
  MembershipOperationKind.acceptOwnershipOffer: 20,
  MembershipOperationKind.declineOwnershipOffer: 6,
  MembershipOperationKind.changeDisplayName: 2,
};

/// The raw values of what the device of a step does to its shared lists.
typedef RandomSharing = ({
  int occurrence,
  int kind,
  int target,
  int choice,
  int fault,
  int repetition,
});

/// At most one of the two is set: the fault of the first request of the
/// operation or that of its first sync round.
typedef DrawnSharingFault = ({SharingFault? request, DrawnFault? round});

/// Draws every value for every step, used or not, so that the operations of a
/// seed depend neither on the state of the run nor on its length. It has a
/// sequence of its own, which leaves everything else the seed draws as it is.
class RandomSharingGenerator {
  RandomSharingGenerator(int seed) : _random = Random(seed + 13 * rawValues);

  final Random _random;

  RandomSharing next() => (
    occurrence: _random.nextInt(rawValues),
    kind: _random.nextInt(rawValues),
    target: _random.nextInt(rawValues),
    choice: _random.nextInt(rawValues),
    fault: _random.nextInt(rawValues),
    repetition: _random.nextInt(rawValues),
  );
}

/// Null leaves the lists as they are.
RandomSharing? pickSharing(RandomSharing drawn) =>
    drawn.occurrence % _stepsPerSharingBlock < _sharingStepsPerBlock
    ? drawn
    : null;

/// Half of the operations stay undisturbed.
DrawnSharingFault pickSharingFault(RandomSharing drawn) {
  final value = drawn.fault ~/ 2;
  if (drawn.fault.isEven) {
    return (request: null, round: null);
  }
  final hitsRequest = value % 3 != 0;
  return (
    request: hitsRequest ? pickTarget(value ~/ 3, SharingFault.values) : null,
    round: hitsRequest
        ? null
        : (
            fault: pickTarget(value ~/ 3, faultsOf(SimulationMode.sequential)),
            target: drawn.choice,
          ),
  );
}

/// Whether the person tries again after a failure.
bool repeatsAfterFailure(RandomSharing drawn) => drawn.repetition.isOdd;

/// What a signed-in device offers its user. A person can also have the link of
/// any invitation of the run.
Set<MembershipOperationKind> possibleSharingKinds({
  required List<LocalList> lists,
  required bool hasInvitation,
  required bool hasInvitationToOwnList,
  required bool isOffline,
  required int displayNameChangeCount,
}) => {
  if (hasInvitation) MembershipOperationKind.join,
  // Without network it fails with a dialog and changes nothing.
  if (!isOffline && displayNameChangeCount < _maxDisplayNameChanges)
    MembershipOperationKind.changeDisplayName,
  if (hasInvitationToOwnList) MembershipOperationKind.revokeInvitation,
  for (final kind in MembershipOperationKind.values)
    if (lists.any((list) => isOfferedFor(kind, list))) kind,
};

/// Whether the device offers the [kind] for the [list]. The other kinds need
/// more than a list.
bool isOfferedFor(MembershipOperationKind kind, LocalList list) {
  final LocalList(:isOwned, :others, :hasOpenOffer, :isOfferedToOwnUser) = list;
  return switch (kind) {
    MembershipOperationKind.createInvitation => isOwned,
    MembershipOperationKind.removeMember ||
    MembershipOperationKind.endSharing => isOwned && others.isNotEmpty,
    MembershipOperationKind.offerOwnership =>
      isOwned && others.isNotEmpty && !hasOpenOffer,
    MembershipOperationKind.withdrawOwnershipOffer => isOwned && hasOpenOffer,
    MembershipOperationKind.leave => !isOwned,
    MembershipOperationKind.acceptOwnershipOffer ||
    MembershipOperationKind.declineOwnershipOffer => isOfferedToOwnUser,
    MembershipOperationKind.revokeInvitation ||
    MembershipOperationKind.join ||
    MembershipOperationKind.changeDisplayName => false,
  };
}

MembershipOperationKind? pickSharingKind(
  int value, {
  required Set<MembershipOperationKind> possible,
}) => possible.isEmpty
    ? null
    : pickTarget(value, [
        for (final kind in MembershipOperationKind.values)
          if (possible.contains(kind))
            for (var share = 0; share < _weights[kind]!; share++) kind,
      ]);

/// Two of three times one of the latest, because most of the earlier ones have
/// ended. Expects the [invitations] in the order of their creation.
T pickInvitation<T>(RandomSharing drawn, List<T> invitations) {
  final candidates = drawn.choice % 3 == 0
      ? invitations
      : invitations.sublist(
          max(0, invitations.length - _recentInvitationCount),
        );
  return pickTarget(drawn.target, candidates);
}
