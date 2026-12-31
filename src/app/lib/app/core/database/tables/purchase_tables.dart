import 'package:drift/drift.dart';

/// The purchase report of the signed-in account that is not settled yet, one
/// row that never leaves the device.
@DataClassName('PurchaseReportRow')
class PurchaseReports extends Table {
  IntColumn get id => integer()();

  /// Unix milliseconds by the clock of RevenueCat: when the customer info that
  /// started the wait was requested. `null` without such customer info.
  IntColumn get customerInfoRequestedAt => integer().nullable()();

  /// Unix milliseconds by the clock of the device: when the backend accepted
  /// the report. `null` until then.
  IntColumn get acceptedAt => integer().nullable()();

  /// Whether the interface waits for the confirmation.
  BoolColumn get awaitsConfirmation => boolean()();

  /// Whether that wait has already lasted longer than usual.
  BoolColumn get takesLonger => boolean()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (id = 1)'];
}
