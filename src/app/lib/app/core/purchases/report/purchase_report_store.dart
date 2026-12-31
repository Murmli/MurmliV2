import 'package:drift/drift.dart';
import 'package:talker/talker.dart';

import '../../concurrency/serial_queue.dart';
import '../../database/app_database.dart';
import '../../sync/sync_core.dart';
import 'purchase_report.dart';

/// The only access to the table of the open purchase report. A failure never
/// throws: the text of a database error contains the purchase data, so only
/// its type is logged.
class PurchaseReportStore {
  PurchaseReportStore(this._database, this._core, this._talker);

  static const _reportId = 1;

  final AppDatabase _database;
  final SyncCore _core;
  final Talker _talker;
  final _operations = SerialQueue();

  /// `null` without a report, and when the local data does not belong to
  /// [accountId].
  Future<PurchaseReport?> read(String accountId) =>
      _access('Reading', accountId, () async {
        final row = await _database
            .select(_database.purchaseReports)
            .getSingleOrNull();
        return row == null
            ? null
            : PurchaseReport(
                customerInfoRequestedAt: _timeOf(row.customerInfoRequestedAt),
                acceptedAt: _timeOf(row.acceptedAt),
                awaitsConfirmation: row.awaitsConfirmation,
                takesLonger: row.takesLonger,
              );
      });

  Future<void> write(String accountId, PurchaseReport report) => _access(
    'Storing',
    accountId,
    () => _database
        .into(_database.purchaseReports)
        .insertOnConflictUpdate(
          PurchaseReportsCompanion.insert(
            id: const Value(_reportId),
            customerInfoRequestedAt: Value(
              report.customerInfoRequestedAt?.millisecondsSinceEpoch,
            ),
            acceptedAt: Value(report.acceptedAt?.millisecondsSinceEpoch),
            awaitsConfirmation: report.awaitsConfirmation,
            takesLonger: report.takesLonger,
          ),
        ),
  );

  Future<void> delete(String accountId) => _access(
    'Deleting',
    accountId,
    () => _database.delete(_database.purchaseReports).go(),
  );

  Future<T?> _access<T>(
    String action,
    String accountId,
    Future<T?> Function() access,
  ) => _operations.add(() async {
    try {
      // Waits until the sync core has bound the local data to the account,
      // which wipes what is stored before.
      await _core.deviceId();
      return await _database.transaction(
        () async => await _belongsTo(accountId) ? await access() : null,
      );
    } on Object catch (error, stackTrace) {
      _talker.error(
        '$action the purchase report failed with ${error.runtimeType}',
        null,
        stackTrace,
      );
      return null;
    }
  });

  Future<bool> _belongsTo(String accountId) async {
    final state = await _database
        .select(_database.syncStates)
        .getSingleOrNull();
    return state?.accountId == accountId;
  }

  DateTime? _timeOf(int? milliseconds) => milliseconds == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
}
