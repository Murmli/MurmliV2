import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../sync/data_types/single_record_data_type.dart';
import '../sync/data_types/sync_command_kind.dart';
import '../sync/data_types/sync_data_type.dart';
import '../sync/data_types/sync_field_reading.dart';

const _mayWriteField = 'mayWrite';
const _mayShareField = 'mayShare';
const _mayTakeOverOwnershipField = 'mayTakeOverOwnership';
const _refundLockedField = 'refundLocked';
const _reasonField = 'reason';

/// What an account may do, the single record of its personal scope with the
/// id of that scope. The server rejects every command on it, so the device
/// never writes it.
class AccountStatusDataType with SingleRecordDataType {
  const AccountStatusDataType();

  @override
  String get name => 'accountStatus';

  @override
  String? get rootScopeKind => null;

  @override
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields) =>
      throw SyncLimitExceededException(dataType: name, field: _mayWriteField);

  @override
  Future<void> writeServerRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) async {
    requireScopeRecordId(scopeId: scopeId, recordId: recordId);
    await database
        .into(database.accountStatuses)
        .insertOnConflictUpdate(
          AccountStatusesCompanion.insert(
            scopeId: scopeId,
            mayWrite: readRequiredField<bool>(fields, _mayWriteField),
            mayShare: readRequiredField<bool>(fields, _mayShareField),
            mayTakeOverOwnership: readRequiredField<bool>(
              fields,
              _mayTakeOverOwnershipField,
            ),
            refundLocked: readRequiredField<bool>(fields, _refundLockedField),
            reason: readRequiredField<String>(fields, _reasonField),
          ),
        );
  }

  @override
  Future<void> createRecordIfMissing(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {}

  @override
  Future<void> updateRecordIfPresent(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {}

  @override
  Future<void> deleteScopeRecords(
    AppDatabase database,
    String scopeId, {
    Set<String> keptRecordIds = const {},
  }) =>
      (database.delete(database.accountStatuses)..where(
            (status) =>
                status.scopeId.equals(scopeId) &
                status.scopeId.isNotIn(keptRecordIds),
          ))
          .go();

  @override
  Future<void> deleteAllRecords(AppDatabase database) =>
      database.delete(database.accountStatuses).go();

  @override
  Future<String?> scopeLabel(AppDatabase database, String scopeId) async =>
      null;
}
