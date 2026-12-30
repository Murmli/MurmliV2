import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/app_database_provider.dart';
import '../../../core/logging/talker_provider.dart';
import '../data/credit_snapshot_store.dart';

part 'credit_snapshot_store_provider.g.dart';

@Riverpod(keepAlive: true)
CreditSnapshotStore creditSnapshotStore(Ref ref) => CreditSnapshotStore(
  ref.watch(appDatabaseProvider),
  ref.watch(talkerProvider),
);
