import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../../ui_kit/components/qr_code/qr_code_matrix.dart';
import '../../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../../ui_kit/foundations/app_colors.dart';
import '../../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../../ui_kit/foundations/app_symbols.dart';
import '../../../../../ui_kit/foundations/themes/buttons/compact_filled_button_theme.dart';
import '../../../models/sharing/invite/invite_failure.dart';
import '../../../models/sharing/invite/invite_state.dart';
import 'invite_failure_text.dart';
import 'open_invitations_section.dart';
import 'shown_invitation.dart';

/// Why the account may not share, and where that can change.
typedef SharingRestriction = ({
  String message,
  String actionLabel,
  VoidCallback onAction,
});

class InviteView extends StatelessWidget {
  const InviteView({
    required this.state,
    required this.restriction,
    required this.qrCode,
    required this.fullValidity,
    required this.now,
    required this.onSendLink,
    required this.onCreate,
    required this.onRetry,
    required this.onRevoke,
    required this.onExpired,
    super.key,
  });

  final InviteState state;

  /// Replaces the shown invitation and the button to create one.
  final SharingRestriction? restriction;

  /// The code of the shown invitation.
  final QrCodeMatrix? qrCode;
  final Duration? fullValidity;

  /// The time of this build, which the remaining times count from.
  final DateTime now;

  /// Receives the place of the button in global coordinates.
  final ValueChanged<Rect> onSendLink;
  final VoidCallback onCreate;
  final VoidCallback onRetry;
  final ValueChanged<String> onRevoke;
  final ValueChanged<String> onExpired;

  @override
  Widget build(BuildContext context) => BottomSheetFrame(
    title: context.t.shoppingList.sharing.invite.title,
    child: FilledButtonTheme(
      data: buildCompactFilledButtonTheme(context),
      child: switch (state) {
        InvitePreparing() => _restrictionNotice(context) ?? const _Preparing(),
        InviteFailed(:final failure) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.space16,
          children: [
            _FailureNotice(
              failure: failure,
              onRetry: failure.reason.isRetryable ? onRetry : null,
            ),
            if (failure.reason != InviteFailureReason.notOwner)
              ?_restrictionNotice(context),
          ],
        ),
        final InviteOpened opened => _buildOpened(context, opened),
      },
    ),
  );

  Widget? _restrictionNotice(BuildContext context) => switch (restriction) {
    (:final message, :final actionLabel, :final onAction) => InlineNotice(
      tone: InlineNoticeTone.info,
      icon: Symbols.card_membership_rounded,
      title: context.t.shoppingList.sharing.invite.errors.mayNotShare.title,
      message: message,
      isLiveRegion: true,
      actionLabel: actionLabel,
      onAction: onAction,
    ),
    null => null,
  };

  Widget _buildOpened(BuildContext context, InviteOpened opened) {
    final qrCode = this.qrCode;
    final failure = opened.failure;
    final restrictionNotice = _restrictionNotice(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.space16,
      children: [
        if (failure != null)
          _FailureNotice(
            failure: failure,
            onRetry: failure.step == InviteStep.load ? onRetry : null,
          ),
        if (restrictionNotice != null)
          restrictionNotice
        else if (opened.shownInvitationId != null && qrCode != null)
          ShownInvitation(
            qrCode: qrCode,
            remaining: opened.shownInvitation?.expiresAt.difference(now),
            fullValidity: fullValidity,
            isValidityLoading: failure?.step != InviteStep.load,
            onSendLink: onSendLink,
            onExpired: () => onExpired(opened.shownInvitationId!),
          )
        else if (opened.isCreating)
          const _Preparing()
        else if (failure?.reason.isRetryable ?? true)
          _NoInvitation(onCreate: onCreate),
        if (opened.openInvitations.isNotEmpty)
          OpenInvitationsSection(
            invitations: opened.openInvitations,
            shownInvitationId: opened.shownInvitationId,
            revokingInvitationId: opened.revokingInvitationId,
            now: now,
            onRevoke: onRevoke,
            onExpired: onExpired,
          ),
      ],
    );
  }
}

class _Preparing extends StatelessWidget {
  const _Preparing();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.symmetric(
      vertical: AppSpacing.space32,
    ),
    child: Column(
      spacing: AppSpacing.space16,
      children: [
        const CircularProgressIndicator(),
        Semantics(
          liveRegion: true,
          child: Text(
            context.t.shoppingList.sharing.invite.preparing,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    ),
  );
}

class _NoInvitation extends StatelessWidget {
  const _NoInvitation({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.invite;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.space16,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            translations.noneShown,
            textAlign: TextAlign.center,
            style: TextTheme.of(context).bodyMedium
                ?.copyWith(color: context.colors.inkSecondary),
          ),
        ),
        FilledButton(onPressed: onCreate, child: Text(translations.create)),
      ],
    );
  }
}

class _FailureNotice extends StatelessWidget {
  const _FailureNotice({required this.failure, required this.onRetry});

  final InviteFailure failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final text = inviteFailureText(context.t, failure);
    return InlineNotice(
      tone: InlineNoticeTone.info,
      icon: failure.reason == InviteFailureReason.unanswered
          ? Symbols.cloud_off_rounded
          : Symbols.error_rounded,
      title: text.title,
      message: text.hint,
      isLiveRegion: true,
      actionLabel: onRetry == null
          ? null
          : context.t.shoppingList.sharing.invite.retry,
      onAction: onRetry,
    );
  }
}
