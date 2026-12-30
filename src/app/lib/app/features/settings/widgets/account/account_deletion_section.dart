import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/compact_progress_indicator.dart';
import '../../../../ui_kit/components/dialogs/slide_to_confirm_dialog.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../providers/account_actions_provider.dart';

class AccountDeletionSection extends ConsumerWidget {
  const AccountDeletionSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runningAction = ref.watch(accountActionsProvider);
    return CardGroup(
      children: [
        ListEntry(
          icon: Symbols.delete_rounded,
          title: context.t.settings.account.deleteAccount,
          isDestructive: true,
          trailing: runningAction == AccountAction.deletion
              ? const CompactProgressIndicator(
                  size: CompactProgressIndicatorSize.small,
                )
              : null,
          onTap: runningAction != null
              ? null
              : () => unawaited(_deleteAccount(context, ref)),
        ),
      ],
    );
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final accountActions = ref.read(accountActionsProvider.notifier);
    final translations = context.t.settings.account.deleteDialog;
    final isConfirmed = await showSlideToConfirmDialog(
      context,
      icon: Symbols.delete_rounded,
      title: translations.title,
      message: translations.message,
      cancelLabel: translations.cancel,
      slideLabel: translations.slideToDelete,
    );
    if (isConfirmed) {
      await accountActions.delete();
    }
  }
}
