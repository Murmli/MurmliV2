import '../../environment/network_fault.dart';
import '../../environment/sharing/sharing_gate.dart';
import '../../recording/membership/membership_operation.dart';

/// What the device shows at the end of an operation on a shared list.
enum SharingOutcome {
  done,

  /// The user has joined, but the round afterwards did not bring the list.
  listDelayed,

  /// The user has left, but the round afterwards did not take the list away.
  leftBeforeSync,

  /// The server does not list the invitation to revoke, so nothing was asked.
  invitationNotListed,
  notSynced,
  unanswered,
  failed,
  notOwner,
  invitationLimitReached,
  memberAlreadyGone,
  ownerCannotLeave,
  offerGone,
  invitationEnded,
  invitationExpired,
}

/// One operation of a device from the tap to its [outcome], with everything it
/// asked the server for.
class SharingAttempt {
  const SharingAttempt({
    required this.deviceName,
    required this.userName,
    required this.kind,
    required this.outcome,
    required this.operations,
    this.listId,
    this.invitationId,
    this.isInvitationNew = false,
    this.hasFailedToRead = false,
    this.requestFault,
    this.roundFault,
    this.isRepeated = false,
    this.isOffline = false,
  });

  final String deviceName;
  final String userName;
  final MembershipOperationKind kind;
  final SharingOutcome outcome;

  /// Those of the device during the attempt, in their order.
  final List<MembershipOperation> operations;

  /// Null for a join and a change of the display name.
  final String? listId;

  /// The invitation that was created, shown, revoked or used.
  final String? invitationId;

  /// The device shows an invitation it did not remember.
  final bool isInvitationNew;

  /// The list of the open invitations led to the [outcome].
  final bool hasFailedToRead;

  /// Only those that took effect.
  final SharingFault? requestFault;
  final NetworkFault? roundFault;

  /// The person tries once more after a failure.
  final bool isRepeated;
  final bool isOffline;
}
