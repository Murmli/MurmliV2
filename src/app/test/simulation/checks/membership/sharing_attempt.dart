import '../../environment/network_fault.dart';
import '../../environment/sharing/sharing_gate.dart';
import '../../recording/account_access/account_access_history.dart';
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

  /// The device knows that the account lacks the right.
  rightMissing,

  /// The server rejected the operation for a right the account has as far as
  /// the device knows.
  lossUnknown,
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
    this.memberId,
    this.displayName,
    this.invitationId,
    this.rememberedInvitationId,
    this.hasFailedToRead = false,
    this.requestFault,
    this.roundFault,
    this.repeatsAfterFailure = false,
    this.isOffline = false,
    this.begin = 0,
    this.rightsBefore,
    this.rightsAfter,
  });

  final String deviceName;
  final String userName;
  final MembershipOperationKind kind;
  final SharingOutcome outcome;

  final List<MembershipOperation> operations;

  /// The list the person chose, for a join that of the invitation. Null only
  /// for a change of the display name.
  final String? listId;

  /// The member the person chose to remove or to offer the list to.
  final String? memberId;

  final String? displayName;

  /// The invitation the person chose to revoke or to join with, or the one the
  /// device shows after inviting.
  final String? invitationId;

  String? get joinInvitationId =>
      kind == MembershipOperationKind.join ? invitationId : null;

  /// The invitation to the list the device remembered before.
  final String? rememberedInvitationId;

  /// The list of the open invitations led to the [outcome].
  final bool hasFailedToRead;

  /// Only those that took effect.
  final SharingFault? requestFault;
  final NetworkFault? roundFault;

  final bool repeatsAfterFailure;
  final bool isOffline;

  /// The tick before its first request.
  final int begin;

  /// Those the device had stored, null if it knew none and the server decides.
  final AccountAccess? rightsBefore;
  final AccountAccess? rightsAfter;
}
