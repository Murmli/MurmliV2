import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../../ui_kit/components/lists/section_label.dart';
import '../../../../../ui_kit/components/motion/countdown_builder.dart';
import '../../../../../ui_kit/components/round_icon_button.dart';
import '../../../../../ui_kit/foundations/app_symbols.dart';
import '../../../models/sharing/invite/open_invitation.dart';
import '../duration_label.dart';

const _progressIndicatorSize = 24.0;

/// Needs a [Material] ancestor, like the entries it draws.
class OpenInvitationsSection extends StatelessWidget {
  const OpenInvitationsSection({
    required this.invitations,
    required this.shownInvitationId,
    required this.revokingInvitationId,
    required this.now,
    required this.onRevoke,
    required this.onExpired,
    super.key,
  });

  final List<OpenInvitation> invitations;
  final String? shownInvitationId;

  /// While one invitation is being revoked, no other can be.
  final String? revokingInvitationId;
  final DateTime now;
  final ValueChanged<String> onRevoke;
  final ValueChanged<String> onExpired;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionLabel(
        text: context.t.shoppingList.sharing.invite.open.title,
        hasDivider: true,
      ),
      for (final invitation in invitations)
        CountdownBuilder(
          key: ValueKey(invitation.invitationId),
          remaining: invitation.expiresAt.difference(now),
          onExpired: () => onExpired(invitation.invitationId),
          builder: (context, remaining) =>
              _buildEntry(context, invitation.invitationId, remaining),
        ),
    ],
  );

  Widget _buildEntry(
    BuildContext context,
    String invitationId,
    Duration remaining,
  ) {
    final translations = context.t.shoppingList.sharing.invite;
    final isShown = invitationId == shownInvitationId;
    return ListEntry(
      variant: ListEntryVariant.menuWithFullSubtitle,
      icon: isShown ? Symbols.qr_code_rounded : Symbols.link_rounded,
      title: isShown ? translations.open.shown : translations.open.other,
      subtitle: translations.validFor(
        duration: durationLabel(context.t, remaining),
      ),
      trailing: invitationId == revokingInvitationId
          ? SizedBox.square(
              dimension: _progressIndicatorSize,
              child: CircularProgressIndicator(
                semanticsLabel: translations.open.revoking,
              ),
            )
          : RoundIconButton(
              variant: RoundIconButtonVariant.plain,
              icon: Symbols.link_off_rounded,
              tooltip: translations.open.revoke,
              onPressed: revokingInvitationId == null
                  ? () => onRevoke(invitationId)
                  : null,
            ),
    );
  }
}
