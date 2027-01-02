import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/strings.g.dart';
import 'app.dart';
import 'core/account_status/account_rights_provider.dart';
import 'core/authentication/signed_in_account_provider.dart';
import 'core/crash_reporting/crash_reporting_provider.dart';
import 'core/haptics/haptics_enabled_provider.dart';
import 'core/purchases/report/purchase_reporter_provider.dart';
import 'core/purchases/subscription/purchases_account_provider.dart';
import 'core/sync/live/live_connection.dart';
import 'core/sync/sync_core.dart';
import 'core/sync/sync_scheduler.dart';
import 'features/credits/providers/credits_refresh_after_purchase_provider.dart';
import 'features/settings/providers/account_settings_sync_provider.dart';
import 'features/settings/providers/app_language_provider.dart';
import 'features/shopping_list/providers/items/credits_refresh_after_refinement_provider.dart';
import 'features/shopping_list/providers/sharing/incoming_invitation_links_provider.dart';

Future<void> startApp(ProviderContainer container) async {
  await container.read(crashReportingProvider.notifier).start();
  await container.read(signedInAccountProvider.notifier).restore();
  container
    ..read(hapticsEnabledProvider)
    ..read(syncCoreProvider)
    // Riverpod pauses a provider nobody listens to together with its own
    // listeners, so read alone would miss a deletion or a return to the app.
    ..listen(accountRightsProvider, (_, _) {})
    ..listen(purchasesAccountProvider, (_, _) {})
    ..listen(purchaseReporterProvider, (_, _) {})
    ..listen(creditsRefreshAfterPurchaseProvider, (_, _) {})
    ..read(syncSchedulerProvider)
    ..read(creditsRefreshAfterRefinementProvider)
    ..read(liveConnectionProvider)
    ..listen(accountSettingsSyncProvider, (_, _) {})
    ..read(incomingInvitationLinksProvider);
  await container.read(selectedAppLanguageProvider).apply();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(child: const MurmliApp()),
    ),
  );
}
