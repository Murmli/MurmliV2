import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/app_database_provider.dart';
import '../../../core/sync/sync_core.dart';
import '../../../core/sync/sync_write_transaction.dart';
import '../app_language.dart';
import '../sync/account_settings_data_type.dart';

part 'account_settings_repository.g.dart';

const _dataType = AccountSettingsDataType();
const _reconciliationId = 1;

/// The values in the account, `null` for a setting the account has not set.
/// [language] may be a key this version does not know.
typedef SyncedAccountSettings = ({String? language, bool? sendErrorReports});

@Riverpod(keepAlive: true)
AccountSettingsRepository accountSettingsRepository(Ref ref) =>
    AccountSettingsRepository(
      ref.watch(appDatabaseProvider),
      ref.watch(syncCoreProvider),
    );

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, without any
/// change.
class AccountSettingsRepository {
  AccountSettingsRepository(this._database, this._syncCore);

  final AppDatabase _database;
  final SyncCore _syncCore;

  /// Emits whenever the settings of the account or the merge marker change.
  Stream<void> watchChanges() => _database
      .tableUpdates(
        TableUpdateQuery.onAllTables([
          _database.accountSettings,
          _database.accountSettingsReconciliations,
        ]),
      )
      .map((_) {});

  /// Merges the settings of the device into the account once per sign-in and
  /// returns the values of the account, `null` while it has no record.
  ///
  /// The language of the device goes into an account without one, unless it
  /// is [AppLanguage.system]. Error reports switched off on the device switch
  /// them off in the account, an account without a value takes the choice of
  /// the device. A device without a choice (`null`) writes nothing about them,
  /// otherwise every new device would switch them off for the whole account.
  Future<SyncedAccountSettings?> reconcileAndRead({
    required AppLanguage deviceLanguage,
    required bool? deviceSendsErrorReports,
  }) => _syncCore.write((transaction) async {
    final scopeId = transaction.personalScopeId;
    var row = await _readRow(scopeId);
    if (!await _isReconciled()) {
      final accountSendsErrorReports = row?.sendErrorReports;
      await _write(transaction, row, {
        if (row?.language == null && deviceLanguage != AppLanguage.system)
          accountSettingsLanguageField: deviceLanguage.key,
        if (deviceSendsErrorReports == false &&
            accountSendsErrorReports != false)
          accountSettingsSendErrorReportsField: false
        else if (deviceSendsErrorReports == true &&
            accountSendsErrorReports == null)
          accountSettingsSendErrorReportsField: true,
      });
      await _database
          .into(_database.accountSettingsReconciliations)
          .insert(
            const AccountSettingsReconciliationsCompanion(
              id: Value(_reconciliationId),
            ),
          );
      row = await _readRow(scopeId);
    }
    return row == null
        ? null
        : (language: row.language, sendErrorReports: row.sendErrorReports);
  });

  Future<void> setLanguage(AppLanguage language) =>
      _syncCore.write((transaction) async {
        final row = await _readRow(transaction.personalScopeId);
        if (row?.language != language.key) {
          await _write(transaction, row, {
            accountSettingsLanguageField: language.key,
          });
        }
      });

  Future<void> setSendErrorReports(bool sendErrorReports) =>
      _syncCore.write((transaction) async {
        final row = await _readRow(transaction.personalScopeId);
        if (row?.sendErrorReports != sendErrorReports) {
          await _write(transaction, row, {
            accountSettingsSendErrorReportsField: sendErrorReports,
          });
        }
      });

  Future<AccountSettingsRow?> _readRow(String scopeId) => (_database.select(
    _database.accountSettings,
  )..where((settings) => settings.scopeId.equals(scopeId))).getSingleOrNull();

  Future<bool> _isReconciled() async =>
      await (_database.select(
        _database.accountSettingsReconciliations,
      )..limit(1)).getSingleOrNull() !=
      null;

  Future<void> _write(
    SyncWriteTransaction transaction,
    AccountSettingsRow? row,
    Map<String, Object?> fields,
  ) async {
    if (fields.isEmpty) {
      return;
    }
    final scopeId = transaction.personalScopeId;
    if (row == null) {
      await transaction.create(
        dataType: _dataType,
        scopeId: scopeId,
        recordId: scopeId,
        fields: fields,
      );
    } else {
      await transaction.setFields(
        dataType: _dataType,
        scopeId: scopeId,
        recordId: scopeId,
        fields: fields,
      );
    }
  }
}
