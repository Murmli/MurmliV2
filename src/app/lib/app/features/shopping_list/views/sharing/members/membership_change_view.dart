import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../ui_kit/components/dialogs/confirmation/async_confirmation_dialog.dart';
import '../../../../../ui_kit/components/dialogs/message_dialog.dart';
import '../../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../../ui_kit/foundations/app_symbols.dart';
import '../../../models/sharing/members/membership_change.dart';
import '../../../models/sharing/members/membership_change_state.dart';
import 'membership_change_text.dart';

/// The dialog that asks before a [change], shows its progress and tells when
/// it did not work out.
class MembershipChangeView extends StatelessWidget {
  const MembershipChangeView({
    required this.change,
    required this.state,
    required this.onConfirm,
    required this.onClose,
    super.key,
  });

  final MembershipChange change;
  final MembershipChangeState state;
  final VoidCallback onConfirm;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.members;
    final state = this.state;
    if (state is MembershipChangeEnded) {
      final text = membershipChangeEndText(context.t, state.end);
      return MessageDialog(
        icon: Symbols.info_rounded,
        title: text.title,
        message: text.message,
        confirmLabel: translations.close,
        onConfirm: onClose,
      );
    }
    final text = membershipChangeText(context.t, change);
    final canCancel =
        state is MembershipChangeAsking || state is MembershipChangeSyncing;
    return AsyncConfirmationDialog(
      icon: switch (change) {
        LeaveList() => Symbols.logout_rounded,
        EndSharing() => Symbols.group_off_rounded,
        RemoveMember() => Symbols.person_remove_rounded,
        OfferOwnership() => Symbols.swap_horiz_rounded,
        WithdrawOwnershipOffer() => Symbols.undo_rounded,
        AcceptOwnershipOffer() => Symbols.check_rounded,
        DeclineOwnershipOffer() => Symbols.close_rounded,
      },
      title: text.title,
      message: text.message,
      confirmLabel: text.confirmLabel,
      cancelLabel: translations.cancel,
      onConfirm: onConfirm,
      onCancel: canCancel ? onClose : null,
      progressText: switch (state) {
        MembershipChangeAsking() => null,
        MembershipChangeSyncing() => translations.syncing,
        _ => translations.requesting,
      },
      notice: _failureNotice(context),
    );
  }

  InlineNotice? _failureNotice(BuildContext context) {
    if (state case MembershipChangeAsking(:final failure?, :final retryAfter)) {
      final text = membershipChangeFailureText(
        context.t,
        change,
        failure,
        retryAfter: retryAfter,
      );
      return InlineNotice(
        tone: InlineNoticeTone.info,
        icon: switch (failure) {
          MembershipChangeFailureReason.notSynced ||
          MembershipChangeFailureReason.unanswered => Symbols.cloud_off_rounded,
          MembershipChangeFailureReason.rateLimited ||
          MembershipChangeFailureReason.failed => Symbols.error_rounded,
        },
        title: text.title,
        message: text.hint,
        isLiveRegion: true,
      );
    }
    return null;
  }
}
