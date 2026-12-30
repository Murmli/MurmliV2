import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../sync_core.dart';

part 'last_synced_at_provider.g.dart';

@riverpod
Stream<DateTime?> lastSyncedAt(Ref ref) =>
    ref.watch(syncCoreProvider).watchLastSyncedAt();
