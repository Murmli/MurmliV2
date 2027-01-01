import 'dart:async';
import 'dart:math';

import 'package:app/app/core/account_profile/display_name_step_due_provider.dart';
import 'package:app/app/core/account_status/account_rights_provider.dart';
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
import 'package:app/app/core/purchases/sdk/purchases_gateway_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/core/sync/data_types/sync_data_types_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:app/app/core/time/clock_provider.dart';
import 'package:app/app/features/settings/providers/account_settings_sync_provider.dart';
import 'package:app/app/features/settings/providers/app_language_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/shopping_list_screen_state_provider.dart';
import 'package:clock/clock.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../helpers/fakes/purchases_gateway.dart';
import '../environment/accounts/fake_auth.dart';
import '../environment/network/redirecting_api_adapter.dart';
import '../environment/sharing/sharing_request_tracker.dart';
import '../notes/note_data_type.dart';
import 'simulated_device.dart';

/// One process life of a [device]: everything that ends with the process.
class DeviceIncarnation {
  DeviceIncarnation._(this.device);

  // Every process finds its preferences through one global variable, so only
  // one device boots at a time.
  static Future<void> _lastBoot = Future.value();

  static Future<DeviceIncarnation> boot(SimulatedDevice device) {
    final boot = _lastBoot.then((_) async {
      final incarnation = DeviceIncarnation._(device);
      await incarnation.run(incarnation._start);
      return incarnation;
    });
    _lastBoot = boot.then<void>((_) {}, onError: (Object _) {});
    return boot;
  }

  final SimulatedDevice device;
  late final ProviderContainer container;
  late final RedirectingApiAdapter _apiAdapter;

  /// Runs [body] in the zone that makes this the device which accesses the
  /// platform.
  T run<T>(T Function() body) =>
      runZoned(body, zoneValues: {#incarnation: this});

  /// Kills the process as far as its sync requests can tell. The device has to
  /// [dispose] it once its round has ended.
  void cutOff() => _apiAdapter.cutOff();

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
        purchasesGatewayProvider.overrideWithValue(FakePurchasesGateway()),
        flavorProvider.overrideWithValue(Flavor.local),
        networkAvailableProvider.overrideWithBuild((_, _) => true),
        appClockProvider.overrideWithValue(Clock(device.readClock)),
        // The provider of the app would wake the scheduler at the sign-in. This
        // one stays halted: it runs the rounds it is asked for, but starts none
        // by itself and no timer.
        syncSchedulerProvider.overrideWith(
          (ref) => SyncScheduler(
            core: ref.watch(syncCoreProvider),
            clock: ref.watch(appClockProvider),
            random: Random(0),
          ),
        ),
        syncDataTypesProvider.overrideWith(
          (ref) => [...syncDataTypes(ref), const NoteDataType()],
        ),
      ],
    );
    _apiAdapter = RedirectingApiAdapter(
      origin: container.read(appEndpointsProvider).api,
      apiInstances: device.apiInstances,
      guard: device.guard,
      deviceName: device.name,
      userName: device.user.name,
      isOffline: () => device.isOffline,
      readClock: device.readClock,
      book: device.book,
      armedFault: device.armedFault,
      gate: device.requestGate,
      sharingGate: device.sharingGate,
      invitationSecrets: device.invitationSecrets,
      observeQueue: device.observeQueue,
      readServerTime: () => device.clock.now,
      readWaitingCommandIds: device.readWaitingCommandIds,
    );
    container.read(apiClientProvider)
      ..httpClientAdapter = _apiAdapter
      ..interceptors.insert(0, SharingRequestTracker(device.sharingGate));
    container.read(authClientProvider).httpClientAdapter = DeviceAuthAdapter(
      auth: device.auth,
      isOffline: () => device.isOffline,
    );
    await container.read(crashReportingProvider.notifier).start();
    await container.read(signedInAccountProvider.notifier).restore();
    container
      ..read(syncCoreProvider)
      // Otherwise a loss the device knows would look unknown.
      ..listen(accountRightsProvider, (_, _) {})
      ..read(accountSettingsSyncProvider)
      ..listen(shoppingListScreenStateProvider, (_, _) {})
      // The app also listens from its start. Read first by a join, the profile
      // of the sign-in would count as newer than the stored one.
      ..listen(displayNameStepDueProvider, (_, _) {});
    await container.read(selectedAppLanguageProvider).apply();
  }
}
