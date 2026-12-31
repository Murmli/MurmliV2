import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:talker_flutter/talker_flutter.dart';

import 'app/core/logging/talker_provider.dart';
import 'app/core/storage/preference_keys.dart';
import 'app/core/storage/shared_preferences_provider.dart';
import 'app/start_app.dart';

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
  await startApp(container);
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
