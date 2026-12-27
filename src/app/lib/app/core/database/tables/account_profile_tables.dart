import 'package:drift/drift.dart';

/// The profile of the account, one row in its personal scope that only the
/// server writes.
@DataClassName('AccountProfileRow')
class AccountProfiles extends Table {
  TextColumn get scopeId => text()();
  TextColumn get displayName => text()();
  BoolColumn get displayNameConfirmed => boolean()();

  @override
  Set<Column<Object>> get primaryKey => {scopeId};
}
