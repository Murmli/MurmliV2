import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../sync/data_types/sync_command_kind.dart';
import '../sync/data_types/sync_data_type.dart';
import '../sync/data_types/sync_field_reading.dart';

const _displayNameField = 'displayName';
const _displayNameConfirmedField = 'displayNameConfirmed';

/// The profile of an account, the single record of its personal scope with the
/// id of that scope. The server rejects every command on it, so the device
/// never writes it.
class AccountProfileDataType implements SyncDataType {
  const AccountProfileDataType();

  @override
  String get name => 'accountProfile';

  @override
  String? get rootScopeKind => null;

  @override
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields) =>
      throw SyncLimitExceededException(
        dataType: name,
        field: _displayNameField,
      );

  @override
  Future<void> writeServerRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) async {
    if (recordId != scopeId) {
      throw const FormatException('the id differs from the scope');
    }
    await database
        .into(database.accountProfiles)
        .insertOnConflictUpdate(
          AccountProfilesCompanion.insert(
            scopeId: scopeId,
            displayName: readRequiredField<String>(fields, _displayNameField),
            displayNameConfirmed: readRequiredField<bool>(
              fields,
              _displayNameConfirmedField,
            ),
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
  Future<void> deleteRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
  }) async {
    if (recordId == scopeId) {
      await deleteScopeRecords(database, scopeId);
    }
  }

  @override
  Future<void> deleteScopeRecords(
    AppDatabase database,
    String scopeId, {
    Set<String> keptRecordIds = const {},
  }) =>
      (database.delete(database.accountProfiles)..where(
            (profile) =>
                profile.scopeId.equals(scopeId) &
                profile.scopeId.isNotIn(keptRecordIds),
          ))
          .go();

  @override
  Future<void> deleteAllRecords(AppDatabase database) =>
      database.delete(database.accountProfiles).go();

  @override
  Future<String?> scopeLabel(AppDatabase database, String scopeId) async =>
      null;
}
