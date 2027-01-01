import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../core/account_status/account_rights_provider.dart';
import '../../../../../core/account_status/current_account_status_provider.dart';
import '../../../../../core/lifecycle/app_foreground_provider.dart';
import '../../../../../core/purchases/report/purchase_report_progress.dart';
import '../../../../../core/purchases/report/purchase_reporter_provider.dart';
import '../../../../../core/time/clock_provider.dart';
import '../../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../credits/models/restriction/account_restriction_of.dart';
import '../../../../credits/models/restriction/restricted_action.dart';
import '../../../../credits/views/account_restriction_texts.dart';
import '../../../../credits/widgets/restriction/show_account_restriction.dart';
import '../../../providers/sharing/invite/invitation_qr_code_provider.dart';
import '../../../providers/sharing/invite/invite_to_list_provider.dart';
import '../../../providers/sharing/invite/remembered_invitations_provider.dart';
import '../../../views/sharing/invite/invite_view.dart';
import '../../sheets/shopping_list_overlays.dart';

/// Lets the owner of a list invite people to it, also when it is shared
/// already.
Future<void> openInviteSheet(BuildContext context, {required String listId}) =>
    showAppBottomSheet<void>(
      context,
      routeSettings: shoppingListOverlaySettings,
      builder: (_, _) => InviteSheet(listId: listId),
    );

class InviteSheet extends ConsumerWidget {
  const InviteSheet({required this.listId, super.key});

  final String listId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The system may suspend the countdowns in the background, so every return
    // needs a new now.
    ref.watch(appForegroundProvider);
    final invite = ref.watch(inviteToListProvider(listId).notifier);
    final restriction = _watchRestriction(context, ref);
    return InviteView(
      state: ref.watch(inviteToListProvider(listId)),
      restriction: restriction,
      qrCode: restriction == null
          ? ref.watch(invitationQrCodeProvider(listId))
          : null,
      fullValidity: ref.watch(
        rememberedInvitationsProvider.select(
          (invitations) => invitations[listId]?.fullValidity,
        ),
      ),
      now: ref.watch(appClockProvider).now(),
      onSendLink: (origin) => unawaited(invite.sendLink(origin: origin)),
      onCreate: invite.create,
      onRetry: invite.retry,
      onRevoke: invite.revoke,
      onExpired: invite.expire,
    );
  }

  SharingRestriction? _watchRestriction(BuildContext context, WidgetRef ref) {
    if (ref.watch(accountRightsProvider.select((rights) => rights.mayShare))) {
      return null;
    }
    final translations = context.t;
    final texts = translations.accountRestriction;
    final purchase = ref.watch(purchaseReporterProvider);
    return (
      message: accountRestrictionMessage(
        translations,
        accountRestrictionOf(ref.watch(currentAccountStatusProvider), purchase),
      ),
      actionLabel: purchase == PurchaseReportProgress.none
          ? texts.toSubscription
          : texts.toPurchase,
      onAction: () => openSubscription(
        ProviderScope.containerOf(context, listen: false),
        RestrictedAction.share,
      ),
    );
  }
}
