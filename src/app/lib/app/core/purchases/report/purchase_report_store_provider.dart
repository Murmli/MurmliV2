import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../database/app_database_provider.dart';
import '../../logging/talker_provider.dart';
import '../../sync/sync_core.dart';
import 'purchase_report_store.dart';

part 'purchase_report_store_provider.g.dart';

@Riverpod(keepAlive: true)
PurchaseReportStore purchaseReportStore(Ref ref) => PurchaseReportStore(
  ref.watch(appDatabaseProvider),
  ref.watch(syncCoreProvider),
  ref.watch(talkerProvider),
);
