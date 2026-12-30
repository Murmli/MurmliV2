import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/network/network_available_provider.dart';
import '../../../../core/sync/status/sync_activity_provider.dart';
import '../../../../core/sync/status/waiting_change_count_provider.dart';
import '../../../../core/sync/sync_activity.dart';
import '../../models/sync_status/sync_status.dart';

part 'sync_status_provider.g.dart';

@riverpod
class CurrentSyncStatus extends _$CurrentSyncStatus {
  @override
  SyncStatus build() {
    final activity = ref.watch(currentSyncActivityProvider);
    final hasWaitingChanges = ref.watch(
      waitingChangeCountProvider.select((count) => (count.value ?? 0) > 0),
    );
    if (!ref.watch(networkAvailableProvider)) {
      return SyncStatus.offline;
    }
    return switch (activity) {
      SyncActivity.backingOff || SyncActivity.stopped => SyncStatus.failing,
      SyncActivity.waitingForServer => SyncStatus.postponed,
      // A retry has not succeeded yet.
      SyncActivity.syncing || SyncActivity.paused
          when stateOrNull == SyncStatus.failing =>
        SyncStatus.failing,
      SyncActivity.syncing || SyncActivity.paused
          when stateOrNull == SyncStatus.postponed =>
        SyncStatus.postponed,
      _ when hasWaitingChanges => SyncStatus.waiting,
      SyncActivity.syncing => SyncStatus.syncing,
      SyncActivity.paused ||
      SyncActivity.idle ||
      SyncActivity.connected ||
      SyncActivity.waitingForNetwork => SyncStatus.synced,
    };
  }
}
