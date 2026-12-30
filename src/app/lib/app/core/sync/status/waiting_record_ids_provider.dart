import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../sync_core.dart';
import 'sync_activity_provider.dart';

part 'waiting_record_ids_provider.g.dart';

@riverpod
Stream<Set<String>> waitingRecordIds(
  Ref ref, {
  required String scopeId,
  required String dataType,
}) {
  // A hold that ends early changes no table, but the round it starts changes
  // the activity.
  ref.watch(currentSyncActivityProvider);
  return ref
      .watch(syncCoreProvider)
      .watchWaitingRecordIds(scopeId: scopeId, dataType: dataType);
}
