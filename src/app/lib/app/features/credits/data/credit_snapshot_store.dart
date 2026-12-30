import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:talker/talker.dart';

import '../../../core/database/app_database.dart';
import '../models/credit_snapshot.dart';
import 'credits_reader.dart';

/// Keeps the last answer of `GET /v1/credits` on the device. A failure never
/// throws: the text of a database error contains the balance, so only its
/// type is logged.
class CreditSnapshotStore {
  const CreditSnapshotStore(this._database, this._talker);

  static const _snapshotId = 1;

  final AppDatabase _database;
  final Talker _talker;

  /// `null` without a readable snapshot, and while the local data does not
  /// belong to [accountId].
  Future<CreditSnapshot?> read(String accountId) async {
    try {
      final row = await _database.transaction(
        () async => await _belongsTo(accountId)
            ? await _database
                  .select(_database.creditSnapshots)
                  .getSingleOrNull()
            : null,
      );
      if (row == null) {
        return null;
      }
      final credits = readCredits(jsonDecode(row.response));
      return credits == null
          ? null
          : CreditSnapshot(
              credits: credits,
              fetchedAt: DateTime.fromMillisecondsSinceEpoch(
                row.fetchedAt,
                isUtc: true,
              ),
            );
    } on Object catch (error, stackTrace) {
      _logFailure('Reading', error, stackTrace);
      return null;
    }
  }

  /// Replaces the snapshot with [response], the body of the answer to a
  /// request of [accountId]. Does nothing while the local data does not
  /// belong to that account.
  Future<void> write({
    required String accountId,
    required Object? response,
    required DateTime fetchedAt,
  }) async {
    try {
      await _database.transaction(() async {
        if (await _belongsTo(accountId)) {
          await _database
              .into(_database.creditSnapshots)
              .insertOnConflictUpdate(
                CreditSnapshotsCompanion.insert(
                  id: const Value(_snapshotId),
                  response: jsonEncode(response),
                  fetchedAt: fetchedAt.millisecondsSinceEpoch,
                ),
              );
        }
      });
    } on Object catch (error, stackTrace) {
      _logFailure('Storing', error, stackTrace);
    }
  }

  // After a change of the account, the data of the previous one stays until
  // the sync core has wiped it.
  Future<bool> _belongsTo(String accountId) async {
    final state = await _database
        .select(_database.syncStates)
        .getSingleOrNull();
    return state?.accountId == accountId;
  }

  void _logFailure(String action, Object error, StackTrace stackTrace) =>
      _talker.error(
        '$action the last credits failed with ${error.runtimeType}',
        null,
        stackTrace,
      );
}
