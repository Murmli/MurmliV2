import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/identifiers/new_uuid.dart';
import '../../../core/sync/sync_core.dart';
import '../models/list_name_order.dart';
import '../models/shopping_list.dart';
import '../models/shopping_list_summary.dart';
import '../sync/shopping_list_data_type.dart';
import 'shopping_list_exceptions.dart';
import 'shopping_list_repository.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, without any
/// change.
class DriftShoppingListRepository implements ShoppingListRepository {
  DriftShoppingListRepository(this._database, this._syncCore);

  final AppDatabase _database;
  final SyncCore _syncCore;

  $ShoppingListsTable get _lists => _database.shoppingLists;
  $ShoppingListItemsTable get _items => _database.shoppingListItems;

  // A list created on this device has no member entry until the server
  // confirms it, and counts as owned.
  Expression<bool> _isOwnedList(Expression<String> listId) => notExistsQuery(
    _database.select(_database.syncMembers)..where(
      (member) =>
          member.scopeId.equalsExp(listId) &
          member.isOwn &
          member.role.equals('owner').not(),
    ),
  );

  @override
  Stream<List<ShoppingListSummary>> watchLists() {
    final openItemCount = _items.id.count(filter: _items.checked.not());
    final isOwned = _isOwnedList(_lists.id);
    final query =
        _database.select(_lists).join([
            leftOuterJoin(
              _items,
              _items.scopeId.equalsExp(_lists.id),
              useColumns: false,
            ),
          ])
          ..addColumns([openItemCount, isOwned])
          ..groupBy([_lists.id]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          ShoppingListSummary(
            id: row.readTable(_lists).id,
            name: row.readTable(_lists).name,
            openItemCount: row.read(openItemCount)!,
            isOwned: row.read(isOwned)!,
          ),
      ]..sort(compareListNames),
    );
  }

  @override
  Stream<ShoppingList?> watchList(String listId) =>
      (_database.select(
        _lists,
      )..where((list) => list.id.equals(listId))).watchSingleOrNull().map(
        (row) => row == null ? null : ShoppingList(id: row.id, name: row.name),
      );

  @override
  Future<String> createList(String name) {
    final listId = newUuid();
    return withShoppingListLimits(
      () => _syncCore.write((transaction) async {
        await transaction.create(
          dataType: const ShoppingListDataType(),
          scopeId: listId,
          recordId: listId,
          fields: {shoppingListNameField: name},
        );
        return listId;
      }),
    );
  }
}
