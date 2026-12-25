import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_round_outcome.dart';
import 'package:app/app/features/settings/providers/account_actions_provider.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_actions_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_entry_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:talker/talker.dart';

import '../../helpers/fakes/crash_reporter.dart';
import '../environment/fake_auth.dart';
import '../environment/loopback_guard.dart';
import '../environment/simulation_clock.dart';
import '../recording/command_ledger.dart';
import '../recording/sync_book.dart';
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
    required this.clock,
    required this.clockOffset,
    required this.guard,
    required this.book,
  });

  final String name;
  final Uri apiTarget;
  final FakeAuth auth;
  final SimulationClock clock;
  final Duration clockOffset;
  final LoopbackGuard guard;
  final SyncBook book;
  late final ledger = CommandLedger(deviceName: name, book: book);
  final preferenceStore = InMemorySharedPreferencesAsync.empty();
  final database = AppDatabase(NativeDatabase.memory());
  final secureEntries = <String, String>{};
  final crashReporter = RecordingCrashReporter();
  final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
  late DeviceIncarnation incarnation;

  /// Refuses every request before it is sent, like a device without network.
  bool isOffline = false;

  Account? get account => incarnation.run(
    () => incarnation.container.read(signedInAccountProvider),
  );

  Future<void> boot() async {
    incarnation = await DeviceIncarnation.boot(this);
  }

  /// Ends the process while it is at rest and starts the next one over the same
  /// stores.
  Future<void> restart() async {
    await settle();
    incarnation.dispose();
    await boot();
    await settle();
    guard.throwIfViolated();
  }

  Future<void> signIn(String email) => incarnation.run(() async {
    final result = await incarnation.container
        .read(signedInAccountProvider.notifier)
        .signInWithEmail(email: email, password: 'simulation-password');
    guard.throwIfViolated();
    if (result != SignInResult.signedIn) {
      fail('$name: the sign-in ended with ${result.name}');
    }
  });

  Future<void> signOut() async {
    await incarnation.run(() async {
      final accountActions = incarnation.container.read(
        accountActionsProvider.notifier,
      );
      if (isOffline) {
        final isSignedOut = await accountActions.signOutLocally();
        guard.throwIfViolated();
        if (!isSignedOut) {
          fail('$name: the sign-out without network failed');
        }
      } else {
        final result = await accountActions.signOut();
        guard.throwIfViolated();
        if (result != SignOutResult.signedOut) {
          fail('$name: the sign-out ended with ${result.name}');
        }
      }
    });
    await _settle(
      (queued) => ledger
        ..observeSignOut()
        ..observe(queued),
    );
  }

  Future<void> completeRound() => incarnation.run(() async {
    for (var round = 0; round < _maxRoundsPerCompletion; round++) {
      final outcome = await _runRound();
      if (outcome is! SyncRoundCompleted) {
        fail('$name: the round ended with $outcome');
      }
      if (!outcome.runAgainImmediately) {
        return;
      }
    }
    fail('$name: another round is due after $_maxRoundsPerCompletion rounds');
  });

  Future<void> synchronize() async {
    await completeRound();
    await settle();
  }

  Future<void> attemptRoundOffline() async {
    await incarnation.run(() async {
      final outcome = await _runRound();
      if (outcome is! SyncRoundFailed) {
        fail('$name: the round without network ended with $outcome');
      }
    });
    await settle();
  }

  Future<SyncRoundOutcome> _runRound() async {
    ledger.observe(await _queuedCommands());
    final outcome = await incarnation.container
        .read(syncCoreProvider)
        .runRound();
    guard.throwIfViolated();
    return outcome;
  }

  Future<List<SyncCommand>> _queuedCommands() =>
      database.select(database.syncCommands).get();

  Future<String> createList(String listName) async {
    final listId = await incarnation.run(() async {
      final result = await incarnation.container
          .read(openedShoppingListProvider.notifier)
          .createList(listName);
      guard.throwIfViolated();
      if (result is! ShoppingWritten) {
        fail('$name: creating the list ended with $result');
      }
      return incarnation.container.read(openedShoppingListProvider).listId!;
    });
    await settle();
    return listId;
  }

  Future<void> addItem({required String listId, required String text}) async {
    await incarnation.run(() async {
      final result = await incarnation.container
          .read(shoppingItemEntryProvider.notifier)
          .submit(listId: listId, text: text);
      guard.throwIfViolated();
      if (result is! ShoppingWritten) {
        fail('$name: adding the item ended with $result');
      }
    });
    await settle();
  }

  Future<void> setChecked(String itemId, {required bool checked}) async {
    await incarnation.run(() async {
      final result = await incarnation.container
          .read(shoppingItemActionsProvider)
          .setChecked(itemId, checked: checked);
      guard.throwIfViolated();
      if (result is! ShoppingWritten) {
        fail('$name: setting the check mark ended with $result');
      }
    });
    await settle();
  }

  /// A notice tells of a change that was lost, which leaves equal states behind.
  Future<void> expectNoNotices() async {
    final notices = await database.select(database.syncNotices).get();
    if (notices.isNotEmpty) {
      fail(
        '$name: sync notices '
        '${notices.map((notice) => notice.toJson()).join(', ')}',
      );
    }
  }

  void expectNoReportedProblem() => expect(
    crashReporter.calls.where((call) => call.startsWith('problem ')),
    isEmpty,
    reason: name,
  );

  /// Waits for the work the providers start without returning a future.
  Future<void> settle() => _settle(ledger.observe);

  /// Like [settle], after the user took back commands no request carried yet.
  Future<void> settleAfterWithdrawal() => _settle(ledger.observeWithdrawal);

  Future<void> _settle(void Function(List<SyncCommand> queued) observeQueue) =>
      incarnation.run(() async {
        int? previousCommandCount;
        for (var pass = 1; pass <= _maxSettlePasses; pass++) {
          await pumpEventQueue();
          await database.customSelect('SELECT 1').get();
          final queued = await _queuedCommands();
          if (pass >= _minSettlePasses &&
              queued.length == previousCommandCount) {
            guard.throwIfViolated();
            observeQueue(queued);
            return;
          }
          previousCommandCount = queued.length;
        }
        guard.throwIfViolated();
        fail('$name: the queue of commands does not come to rest');
      });

  Future<void> close() async {
    _printHistoryOnFailure();
    incarnation.dispose();
    await database.close();
  }

  void _printHistoryOnFailure() => printOnFailure(
    [
      for (final entry in talker.history)
        '$name: ${entry.generateTextMessage().replaceAll('\n', ' ')}',
    ].join('\n'),
  );
}
