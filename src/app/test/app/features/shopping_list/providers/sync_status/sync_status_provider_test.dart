import 'dart:async';

import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/status/sync_activity_provider.dart';
import 'package:app/app/core/sync/status/waiting_change_count_provider.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/providers/sync_status/sync_status_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

void main() {
  late ProviderContainer container;
  late StreamController<int> waitingChangeCounts;

  setUp(() {
    waitingChangeCounts = StreamController();
    addTearDown(waitingChangeCounts.close);
    container = ProviderContainer.test(
      overrides: [
        networkAvailableProvider.overrideWithBuild((ref, notifier) => true),
        currentSyncActivityProvider.overrideWithBuild(
          (ref, notifier) => SyncActivity.idle,
        ),
        waitingChangeCountProvider.overrideWith(
          (ref) => waitingChangeCounts.stream,
        ),
      ],
    )..listen(currentSyncStatusProvider, (_, _) {});
  });

  SyncStatus statusDuring(SyncActivity activity) {
    container.read(currentSyncActivityProvider.notifier).state = activity;
    return container.read(currentSyncStatusProvider);
  }

  SyncStatus statusWithNetwork({required bool isAvailable}) {
    container.read(networkAvailableProvider.notifier).state = isAvailable;
    return container.read(currentSyncStatusProvider);
  }

  Future<void> wait(int changeCount) async {
    waitingChangeCounts.add(changeCount);
    await pumpEventQueue();
  }

  for (final (activity, status, statusWithWaitingChanges) in const [
    (SyncActivity.stopped, SyncStatus.failing, SyncStatus.failing),
    (SyncActivity.paused, SyncStatus.synced, SyncStatus.waiting),
    (SyncActivity.idle, SyncStatus.synced, SyncStatus.waiting),
    (SyncActivity.connected, SyncStatus.synced, SyncStatus.waiting),
    (SyncActivity.syncing, SyncStatus.syncing, SyncStatus.waiting),
    (SyncActivity.backingOff, SyncStatus.failing, SyncStatus.failing),
    (SyncActivity.waitingForServer, SyncStatus.postponed, SyncStatus.postponed),
    (SyncActivity.waitingForNetwork, SyncStatus.synced, SyncStatus.waiting),
  ]) {
    test('while ${activity.name} the status is ${status.name}, with waiting '
        'changes ${statusWithWaitingChanges.name} and without a network '
        'offline', () async {
      expect(statusDuring(activity), status);

      await wait(2);
      expect(
        container.read(currentSyncStatusProvider),
        statusWithWaitingChanges,
      );

      expect(statusWithNetwork(isAvailable: false), SyncStatus.offline);
    });
  }

  for (final (activity, status) in const [
    (SyncActivity.backingOff, SyncStatus.failing),
    (SyncActivity.waitingForServer, SyncStatus.postponed),
  ]) {
    test('${status.name} survives a retry and going to the background and ends '
        'with a completed round', () {
      expect(statusDuring(activity), status);
      expect(statusDuring(SyncActivity.syncing), status);
      expect(statusDuring(SyncActivity.paused), status);
      expect(statusDuring(SyncActivity.syncing), status);
      expect(statusDuring(SyncActivity.connected), SyncStatus.synced);
      expect(statusDuring(SyncActivity.syncing), SyncStatus.syncing);
    });

    test('${status.name} survives a retry that sends the waiting '
        'changes', () async {
      await wait(1);
      expect(statusDuring(activity), status);
      expect(statusDuring(SyncActivity.syncing), status);

      await wait(0);
      expect(container.read(currentSyncStatusProvider), status);
      expect(statusDuring(SyncActivity.idle), SyncStatus.synced);
    });
  }

  test('failing and postponed follow the outcome of the last retry', () {
    expect(statusDuring(SyncActivity.waitingForServer), SyncStatus.postponed);
    expect(statusDuring(SyncActivity.syncing), SyncStatus.postponed);
    expect(statusDuring(SyncActivity.backingOff), SyncStatus.failing);
    expect(statusDuring(SyncActivity.syncing), SyncStatus.failing);
    expect(statusDuring(SyncActivity.waitingForServer), SyncStatus.postponed);
  });

  test('a round after an outage of the network does not count as failing', () {
    expect(statusDuring(SyncActivity.backingOff), SyncStatus.failing);
    expect(statusWithNetwork(isAvailable: false), SyncStatus.offline);
    expect(statusDuring(SyncActivity.syncing), SyncStatus.offline);

    expect(statusWithNetwork(isAvailable: true), SyncStatus.syncing);
  });
}
