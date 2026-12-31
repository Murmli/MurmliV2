import 'package:drift/drift.dart';

/// The last answer about the credits of the signed-in account, one row.
/// [response] is the body as JSON text, so a new field needs no migration.
@DataClassName('CreditSnapshotRow')
class CreditSnapshots extends Table {
  IntColumn get id => integer()();
  TextColumn get response => text()();

  /// Unix milliseconds by the clock of the device.
  IntColumn get fetchedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (id = 1)'];
}
