import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/identifiers/new_uuid.dart';
import '../../../../../ui_kit/components/dialogs/confirmation/async_confirmation_dialog.dart';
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
    ref.listen(provider, (_, state) {
      if (state is MembershipChangeDone) {
        close();
      }
    });
    return MembershipChangeView(
      change: change,
      state: ref.watch(provider),
      onConfirm: ref.read(provider.notifier).confirm,
      onClose: close,
    );
  }
}
