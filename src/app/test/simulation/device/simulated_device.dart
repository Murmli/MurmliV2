import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_round_outcome.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/settings/providers/account_actions_provider.dart';
import 'package:app/app/features/settings/providers/account_settings_sync_provider.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:app/app/features/shopping_list/models/writing/held_shopping_write.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/categories/shopping_category_order_actions_provider.dart';
import 'package:app/app/features/shopping_list/providers/categories/shopping_category_order_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_actions_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_entry_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_actions_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:talker/talker.dart';

import '../../helpers/fakes/crash_reporter.dart';
import '../environment/accounts/fake_auth.dart';
import '../environment/accounts/simulated_user.dart';
import '../environment/api_instances.dart';
import '../environment/loopback_guard.dart';
import '../environment/network_fault.dart';
import '../environment/request_hold.dart';
import '../environment/sharing/invitation_secrets.dart';
import '../environment/sharing/sharing_gate.dart';
import '../environment/simulation_clock.dart';
import '../notes/device_notes.dart';
import '../notes/note_data_type.dart';
import '../recording/command_ledger.dart';
import '../recording/sync_book.dart';
import 'device_incarnation.dart';
import 'device_sharing.dart';
import 'device_snapshot.dart';
import 'held_round.dart';
import 'shopping_undo.dart';
import 'writing/device_changes.dart';
import 'writing/rejected_settings_rule.dart';

const _maxRoundsPerSynchronization = 5;
const _minSettlePasses = 3;
const _maxSettlePasses = 50;

typedef _RoundResult = ({SyncRoundOutcome outcome, NetworkFault? fault});

List<SimulatedDevice> devicesOf(
  SimulatedUser user,
  List<SimulatedDevice> devices,
) => [
  for (final device in devices)
    if (device.user == user) device,
];

/// A device without a user interface, built from the providers of the app.
/// Its stores live as long as the device, so they survive another [boot].
class SimulatedDevice {
  SimulatedDevice({
    required this.name,
    required this.user,
    required this.apiInstances,
    required this.auth,
    required this.clock,
    required this.clockOffset,
    required this.guard,
    required this.book,
    required this.invitationSecrets,
  });

  final String name;
  final SimulatedUser user;
  final ApiInstances apiInstances;
  final FakeAuth auth;
  final SimulationClock clock;
  Duration clockOffset;
  final LoopbackGuard guard;
  final SyncBook book;
  final InvitationSecrets invitationSecrets;
  late final ledger = CommandLedger(deviceName: name, book: book);
  late final changes = DeviceChanges(this);
  late final _rejectedSettings = RejectedSettingsRule(
    deviceName: name,
    book: book,
  );
  late final undo = ShoppingUndo(this);
  late final notes = DeviceNotes(this);
  late final sharing = DeviceSharing(this);
  late final armedFault = ArmedFault(deviceName: name);
  final requestGate = RequestGate();
  final sharingGate = SharingGate();
  HeldRound? _heldRound;
  final preferenceStore = InMemorySharedPreferencesAsync.empty();
  final database = openDeviceDatabase();
  final secureEntries = <String, String>{};
  final crashReporter = RecordingCrashReporter();
  final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
  late DeviceIncarnation incarnation;

  /// Refuses every request before it is sent, like a device without network.
  bool isOffline = false;

  Account? get account => incarnation.run(
    () => incarnation.container.read(signedInAccountProvider),
  );

  DateTime readClock() => clock.now.add(clockOffset);

  Future<void> boot() async {
    incarnation = await DeviceIncarnation.boot(this);
  }

  /// Ends the process and starts the next one over the same stores. The process
  /// is at rest, unless its round is held.
  Future<void> restart() async {
    if (_heldRound == null) {
      await settle();
    } else {
      final before = await readLocalData(database);
      incarnation.cutOff();
      await _releaseHeldRound(HeldRoundEnd.cutShort);
      await expectUnchanged(since: before, cause: 'the killed process');
    }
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
    final wasRoundHeld = isRoundHeld;
    if (wasRoundHeld) {
      await _releaseHeldRound(HeldRoundEnd.cutShort);
    }
    await _settleWithoutAccount();
    if (wasRoundHeld) {
      await _expectNothingLeft(since: 'the sign-out during a round');
    }
  }

  Future<void> _expectNothingLeft({required String since}) async {
    final snapshot = await readDeviceSnapshot(database);
    final filled = [
      for (final MapEntry(key: table, value: rows) in snapshot.entries)
        if (rows.isNotEmpty) table,
    ];
    if (filled.isNotEmpty) {
      fail('$name: after $since $filled hold data');
    }
  }

  Future<void> deleteAccount() async {
    await incarnation.run(() async {
      final result = await incarnation.container
          .read(accountActionsProvider.notifier)
          .delete();
      guard.throwIfViolated();
      if (result != AccountDeletionResult.deleted) {
        fail('$name: the deletion of the account ended with ${result.name}');
      }
    });
    await _settleWithoutAccount();
  }

  /// Runs a round after another device deleted the account. Returns whether
  /// the server told the device of it. Otherwise its access token was due and
  /// auth refused to renew it, so the round sent nothing.
  Future<bool> synchronizeAfterAccountDeletion() async {
    final previousRefusalCount = auth.refusedTokenRequestCount;
    final previousRequestCount = requestGate.requestCount;
    late final bool isRefused;
    await incarnation.run(() async {
      final outcome = await _runRound();
      isRefused = auth.refusedTokenRequestCount > previousRefusalCount;
      final isExpected = isRefused
          ? outcome is SyncRoundFailed &&
                requestGate.requestCount == previousRequestCount
          : outcome is SyncRoundAccountGone;
      if (!isExpected) {
        fail(
          '$name: the round after the deletion of the account ended with '
          '$outcome',
        );
      }
    });
    await _settleWithoutAccount();
    return !isRefused;
  }

  /// Restarts after another device deleted the account, which the new process
  /// learns from auth.
  Future<void> restartAfterAccountDeletion() async {
    await settle();
    incarnation.dispose();
    await boot();
    await _settleWithoutAccount();
  }

  Future<void> _settleWithoutAccount() => _settle((queued) {
    _expectSignedOut();
    ledger
      ..observeSignOut()
      ..observe(queued);
  });

  void _expectSignedOut() {
    if (account != null) {
      fail('$name: is still signed in');
    }
  }

  Future<void> expectNoAccount() async {
    _expectSignedOut();
    await _expectNothingLeft(since: 'the deletion of the account');
    await expectNoNotices();
  }

  /// Runs rounds until none is due. It ends after the first round if [fault]
  /// took effect in it, and returns that fault. What the fault held up waits for
  /// a later round. Only an abandoned request is followed by the next round at
  /// once, so that the two overlap.
  Future<NetworkFault?> synchronize({
    DrawnFault? fault,
  }) => incarnation.run(() async {
    final heldRound = _heldRound;
    if (heldRound == null) {
      final before = fault == null ? null : await readLocalData(database);
      final first = await _runWithFault(fault, _runRound);
      return _completeRounds(first, before: before);
    }
    if (heldRound.request.isReached) {
      final followUp = await _runWithFault(
        fault,
        () => _runFollowUpRound(heldRound),
      );
      return _completeRounds(
        followUp,
        // Unless the first round had to leave everything as it was, nothing
        // here can tell apart what each of the two changed.
        before: heldRound.request.isAnswerOutdated ? heldRound.before : null,
      );
    }
    final first = await _runWithFault(
      fault,
      () => heldRound.track(_runRound()),
    );
    switch (await heldRound.end) {
      case HeldRoundEnd.resumed:
        return _completeRounds(first, before: heldRound.before);
      case HeldRoundEnd.followedUp:
        _expectOutcome(first);
      case HeldRoundEnd.outdated:
        _expectOutcome(first);
        if (first.outcome case SyncRoundCompleted(runAgainImmediately: true)) {
          fail('$name: the round with an outdated answer demands another');
        }
      case HeldRoundEnd.cutShort:
        if (first.outcome is! SyncRoundFailed) {
          fail('$name: the round cut short ended with ${first.outcome}');
        }
    }
    return first.fault;
  });

  bool get isRoundHeld => _heldRound != null;

  /// Runs [step], whose next round is held at [point], and [meanwhile] while the
  /// request waits. [meanwhile] may end the hold, otherwise its end does.
  Future<void> holdRound(
    HoldPoint point, {
    required Future<void> Function() step,
    required Future<void> Function() meanwhile,
  }) async {
    final heldRound = HeldRound(requestGate.holdNext(point));
    _heldRound = heldRound;
    final stepEnd = step()..ignore();
    await Future.any([heldRound.request.reached, stepEnd]);
    if (!heldRound.request.isReached) {
      fail('$name: the held step ended without a sync request');
    }
    try {
      await meanwhile();
      if (_heldRound != null) {
        await _releaseHeldRound(HeldRoundEnd.resumed);
      }
    } on Object {
      if (_heldRound != null) {
        await _releaseHeldRound(HeldRoundEnd.followedUp);
      }
      await stepEnd.then((_) {}, onError: (Object _) {});
      rethrow;
    }
    await stepEnd;
  }

  Future<void> _releaseHeldRound(HeldRoundEnd end) async {
    final heldRound = _heldRound!;
    final before = await readLocalData(database);
    _heldRound = null;
    await heldRound.release(end, before: before);
  }

  Future<_RoundResult> _runWithFault(
    DrawnFault? fault,
    Future<SyncRoundOutcome> Function() run,
  ) async {
    final roundFault = fault == null ? null : armedFault.arm(fault);
    final outcome = await run();
    return (outcome: outcome, fault: roundFault?.finish());
  }

  /// [before] is the local data the round [first] had to leave as it was if its
  /// fault made it fail.
  Future<NetworkFault?> _completeRounds(
    _RoundResult first, {
    required DeviceSnapshot? before,
  }) async {
    _expectOutcome(first);
    var (:outcome, :fault) = first;
    final isAbandoned = fault == NetworkFault.requestAbandoned;
    if (fault != null) {
      if (!isAbandoned) {
        await settle();
      }
      if (outcome is! SyncRoundCompleted && before != null) {
        await expectUnchanged(
          since: before,
          cause: 'the round with the fault ${fault.name}',
        );
      }
    }
    if (fault == null || isAbandoned) {
      for (
        var rounds = 1;
        isAbandoned && rounds == 1 || _isAnotherRoundDue(outcome);
        rounds++
      ) {
        if (rounds == _maxRoundsPerSynchronization) {
          fail('$name: another round is due after $rounds rounds');
        }
        outcome = await _runRound();
      }
      await settle();
    }
    return fault;
  }

  bool _isAnotherRoundDue(SyncRoundOutcome outcome) => switch (outcome) {
    SyncRoundCompleted(:final runAgainImmediately) => runAgainImmediately,
    _ => fail('$name: the round ended with $outcome'),
  };

  void _expectOutcome(_RoundResult round) {
    final (:outcome, :fault) = round;
    final isExpected = switch (fault) {
      null ||
      NetworkFault.commandFailed ||
      NetworkFault.commandAccepted => outcome is SyncRoundCompleted,
      NetworkFault.retryAfter =>
        outcome == const SyncRoundRetryAfter(faultRetryAfter),
      NetworkFault.requestLost ||
      NetworkFault.serverUnavailable ||
      NetworkFault.foreignBadRequest ||
      NetworkFault.answerLost ||
      NetworkFault.errorAfterProcessing ||
      NetworkFault.answerTruncated ||
      NetworkFault.requestAbandoned => outcome is SyncRoundFailed,
    };
    if (!isExpected) {
      fail(
        fault == null
            ? '$name: the round ended with $outcome'
            : '$name: the round with the fault ${fault.name} ended with '
                  '$outcome',
      );
    }
  }

  /// Leaves out the rows that taking back [takenBack] may change.
  Future<void> expectUnchanged({
    required DeviceSnapshot since,
    required String cause,
    HeldShoppingWrite takenBack = const HeldShoppingWrite(),
  }) async {
    final differences = await _describeChanges(since, takenBack: takenBack);
    if (differences.isNotEmpty) {
      fail(['$name: $cause changed local data:', ...differences].join('\n'));
    }
  }

  Future<List<String>> _describeChanges(
    DeviceSnapshot since, {
    HeldShoppingWrite takenBack = const HeldShoppingWrite(),
  }) async => describeDifferences(
    firstName: 'before',
    first: withoutHeldWrite(since, takenBack),
    secondName: 'after',
    second: withoutHeldWrite(await readLocalData(database), takenBack),
  );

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
    await observeQueue();
    final outcome = await incarnation.container
        .read(syncCoreProvider)
        .runRound();
    guard.throwIfViolated();
    return outcome;
  }

  /// Asks twice for a round while [heldRound] runs, which has to lead to exactly
  /// one more request, and only after that round ended.
  Future<SyncRoundOutcome> _runFollowUpRound(HeldRound heldRound) async {
    await observeQueue();
    final core = incarnation.container.read(syncCoreProvider);
    final isAnswerOutdated = heldRound.request.isAnswerOutdated;
    final followUpRequest = isAnswerOutdated
        ? requestGate.holdNext(HoldPoint.beforeSending)
        : null;
    final previousRequestCount = requestGate.requestCount;
    final calls = [core.runRound(), core.runRound()];
    await pumpEventQueue();
    await _releaseHeldRound(
      isAnswerOutdated ? HeldRoundEnd.outdated : HeldRoundEnd.followedUp,
    );
    final traces = followUpRequest == null
        ? const <String>[]
        : await _findTracesOfAnswer(
            heldRound,
            followUpRequest,
            followUpEnd: calls.first,
          );
    final outcomes = await Future.wait(calls);
    guard.throwIfViolated();
    if (heldRound.request.wasOvertaken) {
      fail('$name: a second round sent its request during the first one');
    }
    if (traces.isNotEmpty) {
      fail(
        [
          '$name: the app applied an answer from before the discarded token:',
          ...traces,
        ].join('\n'),
      );
    }
    final requestCount = requestGate.requestCount - previousRequestCount;
    if (requestCount != 1) {
      fail(
        '$name: two calls during a round led to $requestCount requests instead '
        'of one',
      );
    }
    if (outcomes.first != outcomes.last) {
      fail('$name: the calls during a round ended differently: $outcomes');
    }
    return outcomes.first;
  }

  /// Looks for what the outdated answer to [heldRound] left behind, while
  /// [followUpRequest] waits, so before the follow-up round changes anything.
  Future<List<String>> _findTracesOfAnswer(
    HeldRound heldRound,
    RequestHold followUpRequest, {
    required Future<void> followUpEnd,
  }) async {
    await Future.any([followUpRequest.reached, followUpEnd]);
    if (!followUpRequest.isReached) {
      return const [];
    }
    final changes = await _describeChanges(heldRound.before);
    followUpRequest.release();
    return [
      if (followUpRequest.carriesToken) 'the next request carries a token',
      ...changes,
    ];
  }

  Future<void> observeQueue() async {
    final queued = await _queuedCommands();
    _rejectedSettings.noteQueue(queued);
    ledger.observe(queued);
  }

  Future<List<SyncCommand>> _queuedCommands() =>
      database.select(database.syncCommands).get();

  Future<Set<String>> readWaitingCommandIds(String scopeId) async => {
    for (final command in await _queuedCommands())
      if (command.scopeId == scopeId) command.id,
  };

  /// During a held round the app has to drop the answer to it.
  Future<NetworkFault?> requestFullState({DrawnFault? fault}) async {
    await perform(
      (container) => container.read(syncCoreProvider).discardToken(),
    );
    final heldRequest = _heldRound?.request;
    if (heldRequest == null || !heldRequest.isReached) {
      return synchronize(fault: fault);
    }
    heldRequest.isAnswerOutdated = true;
    final previousExchangeCount = book.exchanges.length;
    final effective = await synchronize(fault: fault);
    for (final exchange in book.exchanges.skip(previousExchangeCount)) {
      if (exchange.deviceName == name &&
          !exchange.hasToken &&
          exchange.response?.coversAllScopes == false) {
        fail(
          '$name: the answer to a request without a token does not cover all '
          'scopes',
        );
      }
    }
    return effective;
  }

  /// The app releases what it holds for its last round in the background, but
  /// still offers to take it back afterwards.
  Future<NetworkFault?> sendToBackground({DrawnFault? fault}) async {
    incarnation.run(
      () => incarnation.container.read(syncCoreProvider).releaseHeldCommands(),
    );
    return synchronize(fault: fault);
  }

  Future<T> perform<T>(
    Future<T> Function(ProviderContainer container) action,
  ) => incarnation.run(() async {
    final result = await action(incarnation.container);
    guard.throwIfViolated();
    return result;
  });

  String? get _openedListId => incarnation.run(
    () => incarnation.container.read(openedShoppingListProvider).listId,
  );

  Future<String> createList(String listName) async =>
      await createListIfAllowed(listName) ??
      fail('$name: the app refused to create the list');

  /// Returns null if the app refused it because the account may not write.
  Future<String?> createListIfAllowed(String listName) async {
    final isWritten = await changes.run(
      'creating the list',
      (container) => container
          .read(openedShoppingListProvider.notifier)
          .createList(listName),
    );
    return isWritten ? _openedListId : null;
  }

  Future<void> openList(String listId) async {
    await perform(
      (container) async =>
          container.read(openedShoppingListProvider.notifier).open(listId),
    );
    expect(_openedListId, listId, reason: '$name: the opened list');
    await settle();
  }

  /// Like every change below, returns false if the app refused it because the
  /// account may not write.
  Future<bool> renameList(String listId, String listName) => changes.run(
    'renaming the list',
    (container) =>
        container.read(shoppingListActionsProvider).rename(listId, listName),
  );

  Future<bool> deleteList(String listId) => changes.run(
    'deleting the list',
    (container) =>
        container.read(openedShoppingListProvider.notifier).deleteList(listId),
    needsRight: false,
  );

  Future<bool> addItem({required String listId, required String text}) =>
      changes.run(
        'adding the item',
        (container) => container
            .read(shoppingItemEntryProvider)
            .submit(listId: listId, text: text),
      );

  Future<bool> editItem(ShoppingItem original, ShoppingItemEdit edit) =>
      changes.run(
        'editing the item',
        (container) =>
            container.read(shoppingItemActionsProvider).update(original, edit),
      );

  Future<bool> setChecked(String itemId, {required bool checked}) =>
      changes.run(
        'setting the check mark',
        (container) => container
            .read(shoppingItemActionsProvider)
            .setChecked(itemId, checked: checked),
      );

  Future<bool> deleteItems(List<String> itemIds) => changes.run(
    'deleting the items',
    (container) => container.read(shoppingItemActionsProvider).delete(itemIds),
  );

  Future<List<MarketCategory>> readCategoryOrder() => perform(
    (container) => container
        .read(shoppingCategoryOrderRepositoryProvider)
        .watchCategoryOrder()
        .first,
  );

  Future<bool> changeCategoryOrder(List<MarketCategory> categories) =>
      changes.run(
        'changing the category order',
        (container) => container
            .read(shoppingCategoryOrderActionsProvider)
            .change(categories),
      );

  Future<bool> resetCategoryOrder() => changes.run(
    'resetting the category order',
    (container) => container.read(shoppingCategoryOrderActionsProvider).reset(),
  );

  /// Returns false if the language applies only on this device, because the
  /// account may not write.
  Future<bool> setLanguage(AppLanguage language) => _setSetting(
    'setting the language',
    (settings) => settings.setLanguage(language),
  );

  /// Returns false if the choice applies only on this device, because the
  /// account may not write.
  Future<bool> setSendErrorReports(bool sendErrorReports) => _setSetting(
    'setting the error reports',
    (settings) => settings.setSendErrorReports(sendErrorReports),
  );

  Future<bool> _setSetting(
    String description,
    Future<void> Function(AccountSettingsSync settings) set,
  ) async {
    final mayWrite = await readMayWrite(database) ?? true;
    await changes.run(description, (container) async {
      await set(container.read(accountSettingsSyncProvider.notifier));
      return const ShoppingWriteResult.written();
    });
    return mayWrite;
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

  List<String> get reportedProblems => [
    for (final call in crashReporter.calls)
      if (call.startsWith('problem ')) call,
  ];

  void expectNoReportedProblem() =>
      expect(reportedProblems, isEmpty, reason: name);

  /// Waits for the work the providers start without returning a future, and for
  /// the requests of the device and the rounds of its scheduler, except a held
  /// round.
  Future<void> settle() => _settle(ledger.observe);

  /// Like [settle], after the user took back the commands [withdrawnIds].
  Future<void> settleAfterWithdrawal(Iterable<String> withdrawnIds) => _settle(
    (queued) => ledger.observeWithdrawal(queued, withdrawnIds: withdrawnIds),
  );

  Future<void> _settle(void Function(List<SyncCommand> queued) observe) =>
      incarnation.run(() async {
        if (_heldRound == null) {
          await _untilSharingRests();
          await requestGate.untilIdle();
          await book.openExchanges.untilNoneOf(name);
        }
        int? previousCommandCount;
        for (var pass = 1; pass <= _maxSettlePasses; pass++) {
          await pumpEventQueue();
          await database.customSelect('SELECT 1').get();
          final queued = await _queuedCommands();
          if (pass >= _minSettlePasses &&
              queued.length == previousCommandCount) {
            guard.throwIfViolated();
            observe(queued);
            await _checkRejectedSettings(queued);
            return;
          }
          previousCommandCount = queued.length;
        }
        guard.throwIfViolated();
        fail('$name: the queue of commands does not come to rest');
      });

  Future<void> _checkRejectedSettings(List<SyncCommand> queued) async {
    if (account == null) {
      _rejectedSettings.forgetAccount();
      return;
    }
    _rejectedSettings.noteQueue(queued);
    final failures = _rejectedSettings.check(
      overrides: await readSettingsOverrides(database),
      mayWrite: await readMayWrite(database),
    );
    if (failures.isNotEmpty) {
      fail(failures.join('\n'));
    }
  }

  /// Nothing else ends a round of the scheduler. It would go on over the
  /// database the next process shares.
  ///
  /// An operation whose list vanishes ends at once, although the app may still
  /// send its request and run the round after the answer.
  Future<void> _untilSharingRests() async {
    final activity = incarnation.container.read(syncSchedulerProvider).activity;
    int requestCount;
    do {
      requestCount = sharingGate.requestCount;
      await sharingGate.untilIdle();
      await _untilNotSyncing(activity);
      await pumpEventQueue();
    } while (requestCount != sharingGate.requestCount ||
        activity.value == SyncActivity.syncing);
  }

  Future<void> _untilNotSyncing(ValueListenable<SyncActivity> activity) async {
    while (activity.value == SyncActivity.syncing) {
      final change = Completer<void>();
      void complete() {
        activity.removeListener(complete);
        change.complete();
      }

      activity.addListener(complete);
      await change.future;
    }
  }

  Future<void> close() async {
    _printHistoryOnFailure();
    if (_heldRound == null) {
      await incarnation.run(_untilSharingRests);
    }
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
