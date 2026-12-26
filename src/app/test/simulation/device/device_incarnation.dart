import 'dart:async';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/authentication/auth_client_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporter_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporting_provider.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/time/clock_provider.dart';
import 'package:app/app/features/settings/providers/account_settings_sync_provider.dart';
import 'package:app/app/features/settings/providers/app_language_provider.dart';
import 'package:app/app/features/shopping_list/data/parser/mock_shopping_item_parser.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_parser_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/shopping_list_screen_state_provider.dart';
import 'package:clock/clock.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../environment/fake_auth.dart';
import '../environment/loopback_guard.dart';
import 'simulated_device.dart';

/// One process life of a [device]: everything that ends with the process.
class DeviceIncarnation {
  DeviceIncarnation._(this.device);

  static Future<DeviceIncarnation> boot(SimulatedDevice device) async {
    final incarnation = DeviceIncarnation._(device);
    await incarnation.run(incarnation._start);
    return incarnation;
  }

  final SimulatedDevice device;
  late final ProviderContainer container;

  /// Runs [body] in the zone that makes this the device which accesses the
  /// platform.
  T run<T>(T Function() body) =>
      runZoned(body, zoneValues: {#incarnation: this});

  void dispose() => run(container.dispose);

  Future<void> _start() async {
    SharedPreferencesAsyncPlatform.instance = device.preferenceStore;
    final preferences = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: PreferenceKeys.all,
      ),
    );
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        talkerProvider.overrideWithValue(device.talker),
        crashReporterProvider.overrideWithValue(device.crashReporter),
        appDatabaseProvider.overrideWithValue(device.database),
        flavorProvider.overrideWithValue(Flavor.local),
        networkAvailableProvider.overrideWithBuild((_, _) => true),
        appClockProvider.overrideWithValue(
          Clock(() => device.clock.now.add(device.clockOffset)),
        ),
        shoppingItemParserProvider.overrideWithValue(
          const MockShoppingItemParser(delay: Duration.zero),
        ),
      ],
    );
    container.read(apiClientProvider).httpClientAdapter = RedirectingApiAdapter(
      origin: container.read(appEndpointsProvider).api,
      target: device.apiTarget,
      guard: device.guard,
      deviceName: device.name,
      isOffline: () => device.isOffline,
      book: device.book,
      armedFault: device.armedFault,
    );
    container.read(authClientProvider).httpClientAdapter = DeviceAuthAdapter(
      auth: device.auth,
      isOffline: () => device.isOffline,
    );
    await container.read(crashReportingProvider.notifier).start();
    await container.read(signedInAccountProvider.notifier).restore();
    container
      ..read(syncCoreProvider)
      ..read(accountSettingsSyncProvider)
      ..listen(shoppingListScreenStateProvider, (_, _) {});
    await container.read(selectedAppLanguageProvider).apply();
  }
}
