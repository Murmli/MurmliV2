import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/data_types/sync_command_kind.dart';
import '../../../core/sync/data_types/sync_data_type.dart';
import '../../../core/sync/data_types/sync_field_reading.dart';

const accountSettingsLanguageField = 'language';
const accountSettingsSendErrorReportsField = 'sendErrorReports';

/// The settings of an account, the single record of its personal scope with
/// the id of that scope. Every setting is its own field group, so a command
/// carries only the settings it changes.
class AccountSettingsDataType implements SyncDataType {
  const AccountSettingsDataType();

  @override
  String get name => 'accountSettings';

  @override
  String? get rootScopeKind => null;

  @override
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields) {
    if (fields.containsKey(accountSettingsLanguageField) &&
        fields[accountSettingsLanguageField] is! String) {
      throw SyncLimitExceededException(
        dataType: name,
        field: accountSettingsLanguageField,
      );
    }
    if (fields.containsKey(accountSettingsSendErrorReportsField) &&
        fields[accountSettingsSendErrorReportsField] is! bool) {
      throw SyncLimitExceededException(
        dataType: name,
        field: accountSettingsSendErrorReportsField,
      );
    }
  }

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
    final language = readOptionalField<String>(
      fields,
      accountSettingsLanguageField,
    );
    final sendErrorReports = readOptionalField<bool>(
      fields,
      accountSettingsSendErrorReportsField,
    );
    await database
        .into(database.accountSettings)
        .insertOnConflictUpdate(
          AccountSettingsCompanion.insert(
            scopeId: scopeId,
            language: Value(language),
            sendErrorReports: Value(sendErrorReports),
          ),
        );
  }

  // A second create of the record acts like setFields at the server: settings
  // it does not send stay as they are.
  @override
  Future<void> createRecordIfMissing(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {
    if (recordId != scopeId) {
      return;
    }
    await database
        .into(database.accountSettings)
        .insert(
          AccountSettingsCompanion.insert(scopeId: scopeId),
          mode: InsertMode.insertOrIgnore,
        );
    await _updateSentSettings(database, scopeId, fields);
  }

  @override
  Future<void> updateRecordIfPresent(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {
    if (recordId == scopeId) {
      await _updateSentSettings(database, scopeId, fields);
    }
  }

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
      (database.delete(database.accountSettings)..where(
            (settings) =>
                settings.scopeId.equals(scopeId) &
                settings.scopeId.isNotIn(keptRecordIds),
          ))
          .go();

  @override
  Future<void> deleteAllRecords(AppDatabase database) =>
      database.delete(database.accountSettings).go();

  @override
  Future<String?> scopeLabel(AppDatabase database, String scopeId) async =>
      null;

  Future<void> _updateSentSettings(
    AppDatabase database,
    String scopeId,
    Map<String, Object?> fields,
  ) async {
    final changes = AccountSettingsCompanion(
      language: fields.containsKey(accountSettingsLanguageField)
          ? Value(fields[accountSettingsLanguageField] as String?)
          : const Value.absent(),
      sendErrorReports: fields.containsKey(accountSettingsSendErrorReportsField)
          ? Value(fields[accountSettingsSendErrorReportsField] as bool?)
          : const Value.absent(),
    );
    if (changes.language.present || changes.sendErrorReports.present) {
      await (database.update(
        database.accountSettings,
      )..where((settings) => settings.scopeId.equals(scopeId))).write(changes);
    }
  }
}
