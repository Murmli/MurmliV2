import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/authentication/signed_in_account_provider.dart';
import '../../../ui_kit/components/dialogs/confirmation_dialog.dart';
import '../../../ui_kit/components/dialogs/message_dialog.dart';
import '../../../ui_kit/components/dialogs/slide_to_confirm_dialog.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../providers/account_actions_provider.dart';
import 'settings_progress_indicator.dart';

class AccountSection extends ConsumerWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t.settings.account;
    final runningAction = ref.watch(accountActionsProvider);
    return SectionCard(
      title: translations.section,
      children: [
        ListEntry(
          icon: Symbols.logout_rounded,
          title: translations.signOut,
          trailing: runningAction == AccountAction.signOut
              ? const SettingsProgressIndicator()
              : null,
          onTap: runningAction != null
              ? null
              : () => unawaited(_signOut(context, ref)),
        ),
        ListEntry(
          icon: Symbols.delete_rounded,
          title: translations.deleteAccount,
          isDestructive: true,
          trailing: runningAction == AccountAction.deletion
              ? const SettingsProgressIndicator()
              : null,
          onTap: runningAction != null
              ? null
              : () => unawaited(_deleteAccount(context, ref)),
        ),
      ],
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final accountActions = ref.read(accountActionsProvider.notifier);
    final result = await accountActions.signOut();
    if (result == SignOutResult.signedOut || !context.mounted) {
      return;
    }
    final offlineTranslations = context.t.settings.account.signOutOfflineDialog;
    final isConfirmed = await showConfirmationDialog(
      context,
      icon: Symbols.logout_rounded,
      title: offlineTranslations.title,
      message: offlineTranslations.message,
      cancelLabel: offlineTranslations.cancel,
      confirmLabel: offlineTranslations.confirm,
    );
    if (!isConfirmed || !context.mounted) {
      return;
    }
    final isSignedOut = await accountActions.signOutLocally();
    if (isSignedOut || !context.mounted) {
      return;
    }
    final failedTranslations = context.t.settings.account.signOutFailedDialog;
    await showMessageDialog(
      context,
      icon: Symbols.error_rounded,
      title: failedTranslations.title,
      message: failedTranslations.message,
      confirmLabel: failedTranslations.confirm,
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
