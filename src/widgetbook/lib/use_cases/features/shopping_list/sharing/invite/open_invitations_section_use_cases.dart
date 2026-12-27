import 'package:app/app/features/shopping_list/views/sharing/invite/open_invitations_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_invitations.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: OpenInvitationsSection,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget defaultOpenInvitationsSection(BuildContext context) => Material(
  type: MaterialType.transparency,
  child: OpenInvitationsSection(
    invitations: sampleInvitations,
    shownInvitationId: sampleShownInvitationId,
    revokingInvitationId: context.knobs.boolean(label: 'Revoking')
        ? sampleInvitations.first.invitationId
        : null,
    now: sampleNow,
    onRevoke: (_) {},
    onExpired: (_) {},
  ),
);
