enum MembershipOperationKind {
  /// Belongs to no list, but every member sees the name.
  changeDisplayName,
  createInvitation,
  revokeInvitation,
  join,
  removeMember,
  leave,
  endSharing,
  offerOwnership,
  withdrawOwnershipOffer,
  acceptOwnershipOffer,
  declineOwnershipOffer,
}

/// One request that changes who is in a list, who owns it or how a member is
/// called, and what the server decided. The secret of an invitation is not
/// kept, so that no failure output can contain one.
class MembershipOperation {
  const MembershipOperation({
    required this.deviceName,
    required this.userName,
    required this.kind,
    required this.scopeId,
    required this.invitationId,
    required this.expiresAt,
    required this.memberId,
    required this.displayName,
    required this.operationId,
    required this.rejection,
    required this.isReceived,
    required this.precedingExchangeCount,
    required this.serverTime,
    required this.waitingCommandIds,
  });

  final String deviceName;
  final String userName;
  final MembershipOperationKind kind;

  /// Null only for [MembershipOperationKind.changeDisplayName].
  final String? scopeId;

  /// Null for a rejected creation and for every kind without an invitation.
  final String? invitationId;

  /// When a created invitation ends, in Unix milliseconds of the server.
  final int? expiresAt;

  /// The member who is removed or offered the ownership.
  final String? memberId;

  /// The name as the device sent it.
  final String? displayName;

  /// The same for a repetition. Creations, revocations and changes of the
  /// display name have none.
  final String? operationId;

  /// The type of the problem without its prefix, or null if the server applied
  /// the operation.
  final String? rejection;

  /// False if the answer of the server never reached the device.
  final bool isReceived;

  /// The number of exchanges the book had when the operation was recorded.
  final int precedingExchangeCount;

  /// When the request was sent, in Unix milliseconds of the server.
  final int serverTime;

  /// The commands of the list that the device had not yet sent at that time.
  /// Empty for a join and a change of the display name, which no round of the
  /// list precedes.
  final Set<String> waitingCommandIds;

  bool get isApplied => rejection == null;
}
