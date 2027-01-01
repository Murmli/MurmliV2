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

/// The values that apply on this device: its own where they differ from the
/// account, otherwise those of the account. `null` for a setting neither has.
/// [language] may be a key this version does not know.
typedef EffectiveAccountSettings = ({String? language, bool? sendErrorReports});

@Riverpod(keepAlive: true)
AccountSettingsRepository accountSettingsRepository(Ref ref) =>
    AccountSettingsRepository(
      ref.watch(appDatabaseProvider),
      ref.watch(syncCoreProvider),
    );

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, without any
/// change. What the account may not write is kept as an override of this
/// device until the account may write again.
class AccountSettingsRepository {
  AccountSettingsRepository(this._database, this._syncCore);

  final AppDatabase _database;
  final SyncCore _syncCore;

  /// Emits whenever something [reconcileAndRead] depends on changes.
  Stream<void> watchChanges() => _database
      .tableUpdates(
        TableUpdateQuery.onAllTables([
          _database.accountSettings,
          _database.accountSettingsReconciliations,
          _database.accountSettingsOverrides,
          _database.accountStatuses,
        ]),
      )
      .map((_) {});

  /// Merges the settings of the device into the account once per sign-in,
  /// transfers the overrides of this device once the account is known to be
  /// allowed to write, and returns the values that apply on the device.
  ///
  /// The language of the device goes into an account without one, unless it
  /// is [AppLanguage.system]. Error reports switched off on the device switch
  /// them off in the account, an account without a value takes the choice of
  /// the device. A device without a choice (`null`) writes nothing about them,
  /// otherwise every new device would switch them off for the whole account.
  Future<EffectiveAccountSettings> reconcileAndRead({
    required AppLanguage deviceLanguage,
    required bool? deviceSendsErrorReports,
  }) => _syncCore.write((transaction) async {
    // Also without the right to write: merged later, off taken from the
    // account would count as a choice of the device and beat a newer on.
    if (!await _isReconciled()) {
      await _mergeDevice(transaction, deviceLanguage, deviceSendsErrorReports);
    }
    if (transaction.isAccountStatusKnown && transaction.mayWrite) {
      await _transferOverrides(transaction);
    }
    final row = await _readRow(transaction.personalScopeId);
    final overrides = await _readOverrides();
    return (
      language: overrides?.language ?? row?.language,
      sendErrorReports: overrides?.sendErrorReports ?? row?.sendErrorReports,
    );
  });

  Future<void> setLanguage(AppLanguage language) =>
      _syncCore.write((transaction) async {
        final row = await _readRow(transaction.personalScopeId);
        if (transaction.mayWrite) {
          await _clearOverrides(
            const AccountSettingsOverridesCompanion(language: Value(null)),
          );
        }
        if (!transaction.mayWrite || row?.language != language.key) {
          await _write(transaction, row, {
            accountSettingsLanguageField: language.key,
          });
        }
      });

  Future<void> setSendErrorReports(bool sendErrorReports) => _syncCore.write((
    transaction,
  ) async {
    final row = await _readRow(transaction.personalScopeId);
    if (transaction.mayWrite) {
      await _clearOverrides(
        const AccountSettingsOverridesCompanion(sendErrorReports: Value(null)),
      );
    }
    if (!transaction.mayWrite || row?.sendErrorReports != sendErrorReports) {
      await _write(transaction, row, {
        accountSettingsSendErrorReportsField: sendErrorReports,
      });
    }
  });

  Future<void> _mergeDevice(
    SyncWriteTransaction transaction,
    AppLanguage deviceLanguage,
    bool? deviceSendsErrorReports,
  ) async {
    final row = await _readRow(transaction.personalScopeId);
    // An override is newer than the preferences if the app ended between
    // writing the two.
    final overrides = await _readOverrides();
    final language = overrides?.language ?? deviceLanguage.key;
    await _write(transaction, row, {
      if (row?.language == null && language != AppLanguage.system.key)
        accountSettingsLanguageField: language,
      accountSettingsSendErrorReportsField: ?_errorReportsToSend(
        device: overrides?.sendErrorReports ?? deviceSendsErrorReports,
        account: row?.sendErrorReports,
      ),
    });
    await _database
        .into(_database.accountSettingsReconciliations)
        .insert(
          const AccountSettingsReconciliationsCompanion(
            id: Value(_reconciliationId),
          ),
        );
  }

  Future<void> _transferOverrides(SyncWriteTransaction transaction) async {
    final overrides = await _readOverrides();
    if (overrides == null) {
      return;
    }
    final row = await _readRow(transaction.personalScopeId);
    await _write(transaction, row, {
      if (overrides.language case final language?
          when language != row?.language)
        accountSettingsLanguageField: language,
      accountSettingsSendErrorReportsField: ?_errorReportsToSend(
        device: overrides.sendErrorReports,
        account: row?.sendErrorReports,
      ),
    });
    await _database.delete(_database.accountSettingsOverrides).go();
  }

  /// `null` if the account keeps its value.
  bool? _errorReportsToSend({required bool? device, required bool? account}) =>
      switch (device) {
        false when account != false => false,
        true when account == null => true,
        _ => null,
      };

  Future<AccountSettingsRow?> _readRow(String scopeId) => (_database.select(
    _database.accountSettings,
  )..where((settings) => settings.scopeId.equals(scopeId))).getSingleOrNull();

  Future<bool> _isReconciled() async =>
      await (_database.select(
        _database.accountSettingsReconciliations,
      )..limit(1)).getSingleOrNull() !=
      null;

  Future<AccountSettingsOverrideRow?> _readOverrides() =>
      _database.select(_database.accountSettingsOverrides).getSingleOrNull();

  Future<void> _clearOverrides(AccountSettingsOverridesCompanion cleared) =>
      _database.update(_database.accountSettingsOverrides).write(cleared);

  Future<void> _write(
    SyncWriteTransaction transaction,
    AccountSettingsRow? row,
    Map<String, Object> fields,
  ) async {
    if (fields.isEmpty) {
      return;
    }
    if (!transaction.mayWrite) {
      await _override(fields);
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

  Future<void> _override(Map<String, Object> fields) => _database
      .into(_database.accountSettingsOverrides)
      .insertOnConflictUpdate(
        AccountSettingsOverridesCompanion(
          id: const Value(accountSettingsOverridesId),
          language: Value.absentIfNull(
            fields[accountSettingsLanguageField] as String?,
          ),
          sendErrorReports: Value.absentIfNull(
            fields[accountSettingsSendErrorReportsField] as bool?,
          ),
        ),
      );
}
