import '../../environment/sharing/sharing_gate.dart';
import '../../recording/membership/membership_operation.dart';
import 'expected_membership.dart';
import 'sharing_attempt.dart';

/// A device shows what the server decided, and without a decision why it asked
/// for none or got no answer. The [access] is that of the user to the list
/// after the attempt. The [joinRejection] is what the invitation demands then.
List<String> checkSharingOutcome(
  SharingAttempt attempt, {
  required ScopeAccess? access,
  required String? joinRejection,
}) {
  final SharingAttempt(:operations, :outcome) = attempt;
  if (_isJustified(attempt, access: access, joinRejection: joinRejection)) {
    return const [];
  }
  final decisions = [
    for (final MembershipOperation(:kind, :rejection, :isReceived)
        in operations)
      '${kind.name} ${rejection ?? 'applied'}'
          '${isReceived ? '' : ', answer lost'}',
  ];
  return [
    'outcome: ${attempt.deviceName}: ${attempt.kind.name} ended with '
        '${outcome.name}, the server decided: '
        '${decisions.isEmpty ? 'nothing' : decisions.join('; ')}',
  ];
}

bool _isJustified(
  SharingAttempt attempt, {
  required ScopeAccess? access,
  required String? joinRejection,
}) {
  final SharingAttempt(
    :kind,
    :operations,
    :hasFailedToRead,
    :requestFault,
    :roundFault,
    :isOffline,
  ) = attempt;
  final last = operations.where((operation) => operation.isReceived).lastOrNull;
  final isApplied = last?.isApplied ?? false;
  final rejection = last?.rejection;
  final isRoundFailed = roundFault != null && !attempt.isRepeated;
  final hasNoAccess =
      access == ScopeAccess.none || access == ScopeAccess.missingScope;
  // A fault hits only one request, so a second try succeeds.
  final lastingRequestFault = attempt.isRepeated ? null : requestFault;
  return switch (attempt.outcome) {
    SharingOutcome.done when kind == MembershipOperationKind.createInvitation =>
      isApplied == attempt.isInvitationNew &&
          (last == null || last.invitationId == attempt.invitationId),
    // A list that is already gone from the device needs no operation.
    SharingOutcome.done => isApplied || hasNoAccess,
    // The round after joining may also send the waiting deletion of the list.
    SharingOutcome.listDelayed =>
      isApplied && (roundFault != null || hasNoAccess),
    SharingOutcome.leftBeforeSync =>
      (isApplied || rejection == 'scope-not-found') && roundFault != null,
    SharingOutcome.invitationNotListed => operations.every(
      (operation) => operation.kind != MembershipOperationKind.revokeInvitation,
    ),
    SharingOutcome.notSynced =>
      operations.isEmpty && (isOffline || isRoundFailed),
    SharingOutcome.unanswered =>
      isOffline ||
          lastingRequestFault == SharingFault.requestLost ||
          lastingRequestFault == SharingFault.answerLost ||
          // Without a confirmed name the app starts a round before the preview.
          kind == MembershipOperationKind.join &&
              operations.isEmpty &&
              isRoundFailed,
    SharingOutcome.failed =>
      lastingRequestFault == SharingFault.serverUnavailable ||
          lastingRequestFault == SharingFault.errorAfterProcessing ||
          rejection == 'scope-not-found' ||
          hasFailedToRead && hasNoAccess,
    SharingOutcome.notOwner =>
      rejection == 'not-scope-owner' ||
          hasFailedToRead && access == ScopeAccess.member,
    SharingOutcome.invitationLimitReached =>
      rejection == 'invitation-limit-reached',
    SharingOutcome.memberAlreadyGone => rejection == 'member-not-found',
    SharingOutcome.ownerCannotLeave => rejection == 'owner-cannot-leave',
    SharingOutcome.offerGone => rejection == 'ownership-offer-not-found',
    SharingOutcome.invitationEnded => joinRejection == 'invitation-not-found',
    SharingOutcome.invitationExpired => joinRejection == 'invitation-expired',
  };
}
