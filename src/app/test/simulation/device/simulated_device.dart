import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/authentication/auth_client_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporter_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporting_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_round_outcome.dart';
import 'package:app/app/features/settings/providers/account_settings_sync_provider.dart';
import 'package:app/app/features/settings/providers/app_language_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/shopping_list_screen_state_provider.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:talker/talker.dart';

import '../../helpers/fakes/crash_reporter.dart';
import '../environment/fake_auth.dart';
import '../environment/loopback_guard.dart';

const _maxRoundsPerCompletion = 5;
const _minSettlePasses = 3;
const _maxSettlePasses = 50;

/// A device without a user interface, built from the providers of the app.
/// Its stores live as long as the device, so they survive another [boot].
class SimulatedDevice {
  SimulatedDevice({
    required this.name,
    required this._apiTarget,
    required this._auth,
  });

  final String name;
  final Uri _apiTarget;
  final FakeAuth _auth;
  final _preferenceStore = InMemorySharedPreferencesAsync.empty();
  final database = AppDatabase(NativeDatabase.memory());
  final crashReporter = RecordingCrashReporter();
  final _talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
  late ProviderContainer _container;

  Future<void> boot() async {
    SharedPreferencesAsyncPlatform.instance = _preferenceStore;
    final preferences = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: PreferenceKeys.all,
      ),
    );
    _container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        talkerProvider.overrideWithValue(_talker),
        crashReporterProvider.overrideWithValue(crashReporter),
        appDatabaseProvider.overrideWithValue(database),
        flavorProvider.overrideWithValue(Flavor.local),
        networkAvailableProvider.overrideWithBuild((_, _) => true),
      ],
    );
    _container
        .read(apiClientProvider)
        .httpClientAdapter = RedirectingApiAdapter(
      origin: _container.read(appEndpointsProvider).api,
      target: _apiTarget,
    );
    _container.read(authClientProvider).httpClientAdapter = _auth;
    await _container.read(crashReportingProvider.notifier).start();
    await _container.read(signedInAccountProvider.notifier).restore();
    _container
      ..read(syncCoreProvider)
      ..read(accountSettingsSyncProvider)
      ..listen(shoppingListScreenStateProvider, (_, _) {});
    await _container.read(selectedAppLanguageProvider).apply();
  }

  Future<void> signIn(String email) async {
    final result = await _container
        .read(signedInAccountProvider.notifier)
        .signInWithEmail(email: email, password: 'simulation-password');
    if (result != SignInResult.signedIn) {
      fail('$name: the sign-in ended with ${result.name}');
    }
  }

  Future<void> completeRound() async {
    for (var round = 0; round < _maxRoundsPerCompletion; round++) {
      final outcome = await _container.read(syncCoreProvider).runRound();
      if (outcome is! SyncRoundCompleted) {
        fail('$name: the round ended with $outcome');
      }
      if (!outcome.runAgainImmediately) {
        return;
      }
    }
    fail('$name: another round is due after $_maxRoundsPerCompletion rounds');
  }

  /// Waits for the work the providers start without returning a future.
  Future<void> settle() async {
    int? previousCommandCount;
    for (var pass = 1; pass <= _maxSettlePasses; pass++) {
      await pumpEventQueue();
      await database.customSelect('SELECT 1').get();
      final commandCount =
          (await database.select(database.syncCommands).get()).length;
      if (pass >= _minSettlePasses && commandCount == previousCommandCount) {
        return;
      }
      previousCommandCount = commandCount;
    }
    fail('$name: the queue of commands does not come to rest');
  }

  Future<void> close() async {
    _container.dispose();
    await database.close();
  }
}
