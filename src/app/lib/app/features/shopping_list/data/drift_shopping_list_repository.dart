import '../../../core/database/app_database.dart';
import '../../../core/identifiers/new_uuid.dart';
import '../../../core/sync/sync_core.dart';
import '../models/shopping_list.dart';
import '../sync/shopping_list_data_type.dart';
import 'shopping_list_repository.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, without any
/// change.
class DriftShoppingListRepository implements ShoppingListRepository {
  DriftShoppingListRepository(this._database, this._syncCore);

  final AppDatabase _database;
  final SyncCore _syncCore;

  @override
  Stream<ShoppingList?> watchList(String listId) =>
      (_database.select(
        _database.shoppingLists,
      )..where((list) => list.id.equals(listId))).watchSingleOrNull().map(
        (row) => row == null ? null : ShoppingList(id: row.id, name: row.name),
      );

  @override
  Future<String> createList(String name) {
    final listId = newUuid();
    return _syncCore.write((transaction) async {
      await transaction.create(
        dataType: const ShoppingListDataType(),
        scopeId: listId,
        recordId: listId,
        fields: {shoppingListNameField: name},
      );
      return listId;
    });
  }
}
