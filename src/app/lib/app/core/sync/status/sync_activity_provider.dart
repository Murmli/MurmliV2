import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../sync_activity.dart';
import '../sync_scheduler.dart';

part 'sync_activity_provider.g.dart';

@Riverpod(keepAlive: true)
class CurrentSyncActivity extends _$CurrentSyncActivity {
  @override
  SyncActivity build() {
    final activity = ref.watch(syncSchedulerProvider).activity;
    // The scheduler may notify while providers build, when no state may change.
    void update() => scheduleMicrotask(() {
      if (ref.mounted) {
        state = activity.value;
      }
    });
    activity.addListener(update);
    ref.onDispose(() => activity.removeListener(update));
    return activity.value;
  }
}
