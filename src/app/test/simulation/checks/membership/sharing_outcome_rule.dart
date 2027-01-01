import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../environment/sharing/sharing_gate.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../recording/membership/membership_operation.dart';
import '../../recording/sync_book.dart';
import '../expected_rows.dart';
import 'expected_membership.dart';
import 'sharing_attempt.dart';

/// A device shows what the server decided, and without a decision why it asked
/// for none or got no answer. The [view] and [isListShown] are those after the
/// attempt. The [exchanges] are all of the run.
List<String> checkSharingOutcome(
  SharingAttempt attempt, {
  required SharingView view,
  required bool isListShown,
  required List<SyncExchange> exchanges,
}) {
  final (:access, :joinRejection, :isInvitationOpen) = view;
  final hasNoAccess =
      access == ScopeAccess.none || access == ScopeAccess.missingScope;
  return [
    if (!_isJustified(
      attempt,
      access: access,
      hasNoAccess: hasNoAccess,
      isListShown: isListShown,
      joinRejection: joinRejection,
    ))
      _describeDecisions(attempt),
    if (attempt.outcome == SharingOutcome.done)
      ..._checkSuccess(
        attempt,
        hasNoAccess: hasNoAccess,
        isListShown: isListShown,
        exchanges: exchanges,
      ),
    ..._checkInvitations(attempt, isInvitationOpen: isInvitationOpen),
    ..._checkKnownLoss(attempt, exchanges: exchanges),
  ];
}

String _describeDecisions(SharingAttempt attempt) {
  final decisions = [
    for (final MembershipOperation(:kind, :rejection, :isReceived)
        in attempt.operations)
      '${kind.name} ${rejection ?? 'applied'}'
          '${isReceived ? '' : ', answer lost'}',
  ];
  return '${_describe(attempt)}, the server decided: '
      '${decisions.isEmpty ? 'nothing' : decisions.join('; ')}';
}

String _describe(SharingAttempt attempt) =>
    'outcome: ${attempt.deviceName}: ${attempt.kind.name} ended with '
    '${attempt.outcome.name}';

/// A device that reports success has the state after its operation.
List<String> _checkSuccess(
  SharingAttempt attempt, {
  required bool hasNoAccess,
  required bool isListShown,
  required List<SyncExchange> exchanges,
}) {
  final SharingAttempt(:kind, :operations, :deviceName) = attempt;
  // No round tells a device about invitations.
  final needsRound =
      kind != MembershipOperationKind.createInvitation &&
      kind != MembershipOperationKind.revokeInvitation &&
      attempt.roundFault == null &&
      operations.isNotEmpty;
  return [
    if (needsRound &&
        !exchanges.any(
          (exchange) =>
              exchange.deviceName == deviceName &&
              exchange.isReceived &&
              exchange.response != null &&
              operations.last.span.endedBefore(exchange.span),
        ))
      '${_describe(attempt)}, but the device received no answer to a round '
          'after it',
    if (kind == MembershipOperationKind.leave && isListShown)
      '${_describe(attempt)}, but the device still shows the list',
    if (kind == MembershipOperationKind.join && !isListShown && !hasNoAccess)
      '${_describe(attempt)}, but the device does not show the list',
  ];
}

/// The app shows the invitation it remembers for as long as that is open, and
/// lists every open one.
List<String> _checkInvitations(
  SharingAttempt attempt, {
  required bool Function(String invitationId) isInvitationOpen,
}) {
  final SharingAttempt(
    :kind,
    :outcome,
    :operations,
    :invitationId,
    :rememberedInvitationId,
  ) = attempt;
  return [
    if (rememberedInvitationId != null &&
        isInvitationOpen(rememberedInvitationId) &&
        operations.any(
          (operation) =>
              operation.kind == MembershipOperationKind.createInvitation,
        ))
      '${_describe(attempt)} and created an invitation, although the '
          'remembered $rememberedInvitationId is open',
    if (kind == MembershipOperationKind.createInvitation &&
        outcome == SharingOutcome.done &&
        !isInvitationOpen(invitationId!))
      '${_describe(attempt)}, but the shown invitation $invitationId is not '
          'open',
    if (outcome == SharingOutcome.invitationNotListed &&
        isInvitationOpen(invitationId!))
      '${_describe(attempt)}, but the invitation $invitationId is open',
  ];
}

/// A device that knows it may not share asks for no invitation until an answer
/// returns the right.
List<String> _checkKnownLoss(
  SharingAttempt attempt, {
  required List<SyncExchange> exchanges,
}) {
  final SharingAttempt(:deviceName, :operations, :begin, :rightsBefore) =
      attempt;
  if (!_deniesSharing(rightsBefore)) {
    return const [];
  }
  final returns = exchanges.where(
    (exchange) =>
        exchange.deviceName == deviceName &&
        exchange.isReceived &&
        exchange.span.begin > begin &&
        _returnsSharing(exchange),
  );
  return [
    for (final MembershipOperation(:kind, :span) in operations)
      if (kind == MembershipOperationKind.createInvitation &&
          !returns.any((exchange) => exchange.span.endedBefore(span)))
        '${_describe(attempt)} and requested an invitation, although the '
            'device knew that the account may not share',
  ];
}

bool _deniesSharing(AccountAccess? rights) => rights?.mayShare == false;

bool _returnsSharing(SyncExchange exchange) =>
    [
      for (final scope in exchange.response?.scopes ?? const <SyncScopeBlock>[])
        ...scope.records,
    ].any(
      (record) => switch (record) {
        SyncRecord(dataType: accountStatus, fields: {'mayShare': true}) => true,
        _ => false,
      },
    );

bool _isJustified(
  SharingAttempt attempt, {
  required ScopeAccess? access,
  required bool hasNoAccess,
  required bool isListShown,
  required String? joinRejection,
}) {
  final SharingAttempt(
    :kind,
    :operations,
    :hasFailedToRead,
    :requestFault,
    :roundFault,
    :isOffline,
    :rightsBefore,
    :rightsAfter,
  ) = attempt;
  final received = operations.where((operation) => operation.isReceived);
  final last = received.where((operation) => operation.kind == kind).lastOrNull;
  final isApplied = last?.isApplied ?? false;
  // Without a revocation it is that of the invitation the sheet had to create.
  final rejection = (last ?? received.lastOrNull)?.rejection;
  final isRoundFailed = roundFault != null && !attempt.repeatsAfterFailure;
  final lastingRequestFault = attempt.repeatsAfterFailure ? null : requestFault;
  final isRejectedForRight =
      rejection ==
      (kind == MembershipOperationKind.acceptOwnershipOffer
          ? 'account-may-not-take-over-ownership'
          : 'account-may-not-share');
  return switch (attempt.outcome) {
    SharingOutcome.done when kind == MembershipOperationKind.createInvitation =>
      last == null
          ? attempt.invitationId == attempt.rememberedInvitationId
          : isApplied && last.invitationId == attempt.invitationId,
    SharingOutcome.done
        when kind == MembershipOperationKind.revokeInvitation ||
            kind == MembershipOperationKind.join ||
            kind == MembershipOperationKind.changeDisplayName =>
      isApplied,
    // A list that is gone from the device leaves nothing to change.
    SharingOutcome.done => isApplied || !isListShown,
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
    SharingOutcome.rightMissing => switch (kind) {
      // The app only learns of it from the server, even if it is stored.
      MembershipOperationKind.acceptOwnershipOffer => isRejectedForRight,
      // Once the device knows, the app hides whatever became of the request.
      MembershipOperationKind.createInvitation =>
        _deniesSharing(rightsAfter) && rejection != 'not-scope-owner' ||
            _deniesSharing(rightsBefore) &&
                (operations.isEmpty || isRejectedForRight),
      _ => false,
    },
    SharingOutcome.lossUnknown => isRejectedForRight,
  };
}
