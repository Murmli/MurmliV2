import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/identifiers/new_uuid.dart';
import '../../../../../ui_kit/components/dialogs/confirmation/async_confirmation_dialog.dart';
import '../../../../credits/models/restriction/restricted_action.dart';
import '../../../../credits/widgets/restriction/show_account_restriction.dart';
import '../../../models/sharing/members/membership_change.dart';
import '../../../models/sharing/members/membership_change_state.dart';
import '../../../providers/sharing/members/change_membership_provider.dart';
import '../../../views/sharing/members/membership_change_view.dart';
import '../../sheets/shopping_list_overlays.dart';

/// Asks before the change and blocks the list until it is decided.
Future<void> openMembershipChangeDialog(
  BuildContext context,
  WidgetRef ref, {
  required String listId,
  required MembershipChange change,
}) {
  final provider = changeMembershipProvider(
    listId: listId,
    change: change,
    firstOperationId: newUuid(),
  );
  return showAsyncConfirmationDialog(
    context,
    routeSettings: shoppingListOverlaySettings,
    onClosing: () => ref.read(provider.notifier).abandon(),
    builder: (_, close) => _MembershipChangeDialog(
      change: change,
      provider: provider,
      close: close,
    ),
  );
}

class _MembershipChangeDialog extends ConsumerWidget {
  const _MembershipChangeDialog({
    required this.change,
    required this.provider,
    required this.close,
  });

  final MembershipChange change;
  final ChangeMembershipProvider provider;
  final VoidCallback close;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(provider);
    // Another route may cover the dialog when the change is done, and only the
    // current route can close.
    final isCurrent = ModalRoute.isCurrentOf(context) ?? false;
    if (state is MembershipChangeDone && isCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) => close());
    }
    if (state is MembershipChangeRestricted && isCurrent) {
      final container = ProviderScope.containerOf(context, listen: false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        close();
        unawaited(
          showAccountRestriction(
            container,
            RestrictedAction.takeOverOwnership,
            routeSettings: shoppingListOverlaySettings,
          ),
        );
      });
    }
    return MembershipChangeView(
      change: change,
      state: state,
      onConfirm: ref.read(provider.notifier).confirm,
      onClose: close,
    );
  }
}
