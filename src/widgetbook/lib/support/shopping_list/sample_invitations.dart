import 'package:app/app/features/shopping_list/models/sharing/invite/open_invitation.dart';

final sampleNow = DateTime.utc(2026, 12, 27, 12);

const sampleShownInvitationId = 'shown';

final sampleInvitations = [
  OpenInvitation(
    invitationId: 'earlier',
    expiresAt: sampleNow.add(const Duration(minutes: 12)),
  ),
  OpenInvitation(
    invitationId: sampleShownInvitationId,
    expiresAt: sampleNow.add(const Duration(minutes: 48)),
  ),
];
