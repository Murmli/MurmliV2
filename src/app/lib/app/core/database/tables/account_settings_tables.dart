import 'package:drift/drift.dart';

/// The settings of the account, one row in its personal scope. `null` means
/// not set in the account; [language] keeps keys this version does not know.
@DataClassName('AccountSettingsRow')
class AccountSettings extends Table {
  TextColumn get scopeId => text()();
  TextColumn get language => text().nullable()();
  BoolColumn get sendErrorReports => boolean().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {scopeId};
}

/// Marks that the settings of the device were merged into the account after
/// the current sign-in. The wipe on sign-out empties it like every table.
@DataClassName('AccountSettingsReconciliationRow')
class AccountSettingsReconciliations extends Table {
  IntColumn get id => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (id = 1)'];
}

/// What was chosen on this device but is not in the account, one row that
/// never leaves the device. `null` means that the device follows the account.
@DataClassName('AccountSettingsOverrideRow')
class AccountSettingsOverrides extends Table {
  IntColumn get id => integer()();
  TextColumn get language => text().nullable()();
  BoolColumn get sendErrorReports => boolean().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (id = 1)'];
}
