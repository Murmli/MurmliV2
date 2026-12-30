import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:talker_flutter/talker_flutter.dart';

import 'app/app.dart';
import 'app/core/authentication/signed_in_account_provider.dart';
import 'app/core/crash_reporting/crash_reporting_provider.dart';
import 'app/core/haptics/haptics_enabled_provider.dart';
import 'app/core/logging/talker_provider.dart';
import 'app/core/storage/preference_keys.dart';
import 'app/core/storage/shared_preferences_provider.dart';
import 'app/core/sync/live/live_connection.dart';
import 'app/core/sync/sync_core.dart';
import 'app/core/sync/sync_scheduler.dart';
import 'app/features/settings/providers/account_settings_sync_provider.dart';
import 'app/features/settings/providers/app_language_provider.dart';
import 'app/features/shopping_list/providers/items/credits_refresh_after_refinement_provider.dart';
import 'app/features/shopping_list/providers/sharing/incoming_invitation_links_provider.dart';
import 'i18n/strings.g.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final talker = TalkerFlutter.init();
  FlutterError.onError = (details) => talker.handle(
    details.exception,
    details.stack,
    details.context?.toString(),
  );
  PlatformDispatcher.instance.onError = (error, stack) {
    talker.handle(error, stack);
    return true;
  };
  LicenseRegistry.addLicense(_assetLicenses);

  final sharedPreferences = await SharedPreferencesWithCache.create(
    cacheOptions: const SharedPreferencesWithCacheOptions(
      allowList: PreferenceKeys.all,
    ),
  );
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sharedPreferences),
      talkerProvider.overrideWithValue(talker),
    ],
  );
  await container.read(crashReportingProvider.notifier).start();
  await container.read(signedInAccountProvider.notifier).restore();
  container
    ..read(hapticsEnabledProvider)
    ..read(syncCoreProvider)
    ..read(syncSchedulerProvider)
    ..read(creditsRefreshAfterRefinementProvider)
    ..read(liveConnectionProvider)
    ..read(accountSettingsSyncProvider)
    ..read(incomingInvitationLinksProvider);
  await container.read(selectedAppLanguageProvider).apply();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(child: const MurmliApp()),
    ),
  );
}

Stream<LicenseEntry> _assetLicenses() async* {
  const assetLicenses = [
    ('Bricolage Grotesque', 'assets/fonts/BricolageGrotesque-OFL.txt'),
    ('Google Sans', 'assets/fonts/GoogleSans-OFL.txt'),
    ('Plus Jakarta Sans', 'assets/fonts/PlusJakartaSans-OFL.txt'),
    ('Lucide', 'assets/icons/categories/Lucide-LICENSE.txt'),
    ('Lucide Lab', 'assets/icons/categories/LucideLab-LICENSE.txt'),
  ];
  for (final (assetName, licenseAsset) in assetLicenses) {
    final licenseText = await rootBundle.loadString(licenseAsset);
    yield LicenseEntryWithLineBreaks([assetName], licenseText);
  }
}
