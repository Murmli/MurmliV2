import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/lifecycle/app_foreground_provider.dart';
import '../../../../../core/time/clock_provider.dart';
import '../../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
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
    return InviteView(
      state: ref.watch(inviteToListProvider(listId)),
      qrCode: ref.watch(invitationQrCodeProvider(listId)),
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
}
