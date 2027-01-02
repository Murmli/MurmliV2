import 'package:drift/drift.dart';

/// What the account may do, one row in its personal scope that only the
/// server writes.
@DataClassName('AccountStatusRow')
class AccountStatuses extends Table {
  TextColumn get scopeId => text()();
  BoolColumn get mayWrite => boolean()();
  BoolColumn get mayShare => boolean()();
  BoolColumn get mayTakeOverOwnership => boolean()();
  BoolColumn get refundLocked => boolean()();
  TextColumn get reason => text()();

  @override
  Set<Column<Object>> get primaryKey => {scopeId};
}
