import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_round_outcome.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:talker/talker.dart';

import '../../helpers/fakes/crash_reporter.dart';
import '../environment/fake_auth.dart';
import 'device_incarnation.dart';

const _maxRoundsPerCompletion = 5;
const _minSettlePasses = 3;
const _maxSettlePasses = 50;

/// A device without a user interface, built from the providers of the app.
/// Its stores live as long as the device, so they survive another [boot].
class SimulatedDevice {
  SimulatedDevice({
    required this.name,
    required this.apiTarget,
    required this.auth,
  });

  final String name;
  final Uri apiTarget;
  final FakeAuth auth;
  final preferenceStore = InMemorySharedPreferencesAsync.empty();
  final database = AppDatabase(NativeDatabase.memory());
  final secureEntries = <String, String>{};
  final crashReporter = RecordingCrashReporter();
  final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
  late DeviceIncarnation incarnation;

  Future<void> boot() async {
    incarnation = await DeviceIncarnation.boot(this);
  }

  Future<void> signIn(String email) => incarnation.run(() async {
    final result = await incarnation.container
        .read(signedInAccountProvider.notifier)
        .signInWithEmail(email: email, password: 'simulation-password');
    if (result != SignInResult.signedIn) {
      fail('$name: the sign-in ended with ${result.name}');
    }
  });

  Future<void> completeRound() => incarnation.run(() async {
    for (var round = 0; round < _maxRoundsPerCompletion; round++) {
      final outcome = await incarnation.container
          .read(syncCoreProvider)
          .runRound();
      if (outcome is! SyncRoundCompleted) {
        fail('$name: the round ended with $outcome');
      }
      if (!outcome.runAgainImmediately) {
        return;
      }
    }
    fail('$name: another round is due after $_maxRoundsPerCompletion rounds');
  });

  /// Waits for the work the providers start without returning a future.
  Future<void> settle() => incarnation.run(() async {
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
  });

  Future<void> close() async {
    incarnation.dispose();
    await database.close();
  }
}
