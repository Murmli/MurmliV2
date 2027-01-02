import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/authentication/signed_in_account_provider.dart';
import '../../../core/haptics/haptics_enabled_provider.dart';
import '../../../core/purchases/report/purchase_report_store_provider.dart';
import '../../../core/purchases/report/purchase_reporter_provider.dart';
import '../../../core/storage/preference_keys.dart';
import '../../../core/storage/shared_preferences_provider.dart';
import '../../shopping_list/providers/items/longer_deletion_undo_provider.dart';
import '../../shopping_list/providers/lists/opened_shopping_list_provider.dart';
import '../../shopping_list/providers/lists/shopping_list_opened_times_provider.dart';
import '../../shopping_list/providers/screen/checked_section_expanded_provider.dart';
import '../../shopping_list/providers/screen/collapsed_shopping_categories_provider.dart';
import 'apple_disconnect_notice_provider.dart';
import 'theme_mode_provider.dart';

part 'account_actions_provider.g.dart';

enum AccountAction { signOut, deletion }

const _preferenceKeysKeptAfterDeletion = {
  PreferenceKeys.appLanguage,
  PreferenceKeys.crashReportingEnabled,
  PreferenceKeys.installed,
};

@Riverpod(keepAlive: true)
class AccountActions extends _$AccountActions {
  @override
  AccountAction? build() => null;

  Future<SignOutResult> signOut() => _whileRunning(
    AccountAction.signOut,
    ref.read(signedInAccountProvider.notifier).signOut,
  );

  Future<bool> signOutLocally() => _whileRunning(
    AccountAction.signOut,
    ref.read(signedInAccountProvider.notifier).signOutLocally,
  );

  Future<AccountDeletionResult> delete() =>
      _whileRunning(AccountAction.deletion, () async {
        final account = ref.read(signedInAccountProvider);
        await _reportOpenPurchase();
        final accountAfterReport = ref.read(signedInAccountProvider);
        if (!identical(accountAfterReport, account)) {
          if (accountAfterReport == null) {
            await _removeDeviceData();
          }
          return AccountDeletionResult.sessionEnded;
        }
        final result = await ref
            .read(signedInAccountProvider.notifier)
            .deleteAccount();
        if (result != AccountDeletionResult.failed) {
          await _removeDeviceData();
        }
        if (result == AccountDeletionResult.deletedWithoutAppleRevocation) {
          ref.read(pendingAppleDisconnectNoticeProvider.notifier).raise();
        }
        return result;
      });

  Future<void> _reportOpenPurchase() async {
    final account = ref.read(signedInAccountProvider);
    if (account != null &&
        await ref.read(purchaseReportStoreProvider).read(account.id) != null) {
      await ref.read(purchaseReporterProvider.notifier).reportBeforeDeletion();
    }
  }

  Future<void> _removeDeviceData() async {
    final preferences = ref.read(sharedPreferencesProvider);
    for (final key in PreferenceKeys.all.difference(
      _preferenceKeysKeptAfterDeletion,
    )) {
      await preferences.remove(key);
    }
    ref.invalidate(appThemeModeProvider);
    ref.invalidate(hapticsEnabledProvider);
    // The rebuild mirrors the default back into AppHaptics right away.
    ref.read(hapticsEnabledProvider);
    ref.invalidate(longerDeletionUndoProvider);
    ref.invalidate(shoppingListOpenedTimesProvider);
    ref.invalidate(checkedSectionExpandedProvider);
    ref.invalidate(collapsedShoppingCategoriesProvider);
    ref.invalidate(openedShoppingListProvider);
  }

  Future<T> _whileRunning<T>(
    AccountAction action,
    Future<T> Function() run,
  ) async {
    state = action;
    try {
      return await run();
    } finally {
      state = null;
    }
  }
}
