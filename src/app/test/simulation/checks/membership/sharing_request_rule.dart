import '../../recording/membership/membership_operation.dart';
import 'sharing_attempt.dart';

/// A device asks the server for exactly what the person chose.
List<String> checkSharingRequests(SharingAttempt attempt) => [
  for (final operation in attempt.operations)
    if (!_mayRequest(attempt.kind, operation.kind))
      'request: ${attempt.deviceName}: ${attempt.kind.name} also requested '
          '${operation.kind.name}'
    else
      ..._checkTarget(operation, attempt),
];

/// The sheet that offers to revoke an invitation also shows one, which it may
/// have to create first.
bool _mayRequest(
  MembershipOperationKind chosen,
  MembershipOperationKind requested,
) =>
    requested == chosen ||
    chosen == MembershipOperationKind.revokeInvitation &&
        requested == MembershipOperationKind.createInvitation;

List<String> _checkTarget(
  MembershipOperation operation,
  SharingAttempt attempt,
) => [
  for (final (subject, requested, chosen) in [
    ('scope', operation.scopeId, attempt.listId),
    ('member', operation.memberId, attempt.memberId),
    ('display name', operation.displayName, attempt.displayName),
    // The id of a new invitation comes from the server.
    if (operation.kind != MembershipOperationKind.createInvitation)
      ('invitation', operation.invitationId, attempt.invitationId),
  ])
    if (requested != chosen)
      'request: ${attempt.deviceName}: ${operation.kind.name} named the '
          '$subject $requested instead of $chosen',
];
