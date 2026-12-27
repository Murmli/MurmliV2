import 'package:dart_mappable/dart_mappable.dart';

part 'open_invitation.mapper.dart';

@MappableClass()
class OpenInvitation with OpenInvitationMappable {
  const OpenInvitation({required this.invitationId, required this.expiresAt});

  final String invitationId;

  /// By the clock of the device.
  final DateTime expiresAt;
}

/// The invitations in an answer that arrived at [receivedAt], `null` when it
/// is unreadable. The clock of the device may be wrong, so only the time that
/// remains by the clock of the server counts.
List<OpenInvitation>? readOpenInvitations(
  Object? body, {
  required DateTime receivedAt,
}) {
  if (body case {
    'invitations': final List<Object?> invitations,
    'serverTime': final int serverTime,
  }) {
    return [
      for (final invitation in invitations)
        if (invitation
            case {
              'invitationId': final String invitationId,
              'expiresAt': final int expiresAt,
            }
            when expiresAt > serverTime)
          OpenInvitation(
            invitationId: invitationId,
            expiresAt: receivedAt.add(
              Duration(milliseconds: expiresAt - serverTime),
            ),
          ),
    ];
  }
  return null;
}
