import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/identifiers/new_uuid.dart';
import '../../../core/sync/sync_core.dart';
import '../models/list_name_order.dart';
import '../models/shopping_limits.dart';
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

  static const _listType = ShoppingListDataType();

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

  Future<bool?> _readOwnership(String listId) {
    final isOwned = _isOwnedList(_lists.id);
    return (_database.selectOnly(_lists)
          ..addColumns([isOwned])
          ..where(_lists.id.equals(listId)))
        .map((row) => row.read(isOwned)!)
        .getSingleOrNull();
  }

  Future<int> _countOwnLists() {
    final count = _lists.id.count();
    return (_database.selectOnly(_lists)
          ..addColumns([count])
          ..where(_isOwnedList(_lists.id)))
        .map((row) => row.read(count)!)
        .getSingle();
  }

  static void _requireValidListName(String trimmedName) {
    if (!isValidListName(trimmedName)) {
      throw ShoppingListLimitExceededException(
        trimmedName.isEmpty
            ? ShoppingListLimit.listNameEmpty
            : ShoppingListLimit.listNameTooLong,
      );
    }
  }

  @override
  Future<String> createList(String name) async {
    final trimmedName = trimName(name);
    _requireValidListName(trimmedName);
    final listId = newUuid();
    return withShoppingListLimits(
      () => _syncCore.write((transaction) async {
        if (await _countOwnLists() >= maxOwnListsPerAccount) {
          throw const ShoppingListLimitExceededException(
            ShoppingListLimit.listsPerAccount,
          );
        }
        await transaction.create(
          dataType: _listType,
          scopeId: listId,
          recordId: listId,
          fields: {shoppingListNameField: trimmedName},
        );
        return listId;
      }),
    );
  }

  @override
  Future<void> renameList(String listId, String name) async {
    final trimmedName = trimName(name);
    _requireValidListName(trimmedName);
    return withShoppingListLimits(
      () => _syncCore.write((transaction) async {
        final stored = await (_database.select(
          _lists,
        )..where((list) => list.id.equals(listId))).getSingleOrNull();
        if (stored == null || stored.name == trimmedName) {
          return;
        }
        await transaction.setFields(
          dataType: _listType,
          scopeId: listId,
          recordId: listId,
          fields: {shoppingListNameField: trimmedName},
        );
      }),
    );
  }

  @override
  Future<void> deleteList(String listId) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      switch (await _readOwnership(listId)) {
        case null:
          return;
        case false:
          throw const ShoppingListNotOwnedException();
        case true:
          await transaction.delete(
            dataType: _listType,
            scopeId: listId,
            recordId: listId,
          );
      }
    }),
  );
}
