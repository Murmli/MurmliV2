import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../sync_core.dart';
import 'sync_activity_provider.dart';

part 'waiting_change_count_provider.g.dart';

@riverpod
Stream<int> waitingChangeCount(Ref ref) {
  // A hold that ends early changes no table, but the round it starts changes
  // the activity.
  ref.watch(currentSyncActivityProvider);
  return ref.watch(syncCoreProvider).watchWaitingChangeCount();
}
