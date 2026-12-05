import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/identifiers/new_uuid.dart';
import '../../../core/sync/sync_core.dart';
import '../models/new_shopping_item.dart';
import '../models/shopping_item.dart';
import '../models/shopping_limits.dart';
import '../sync/shopping_list_item_data_type.dart';
import 'shopping_item_mapping.dart';
import 'shopping_item_repository.dart';
import 'shopping_list_exceptions.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, without any
/// change. The recipe link is a local row that never reaches the sync core.
class DriftShoppingItemRepository implements ShoppingItemRepository {
  DriftShoppingItemRepository(this._database, this._syncCore);

  final AppDatabase _database;
  final SyncCore _syncCore;

  static const _itemType = ShoppingListItemDataType();

  $ShoppingListItemsTable get _items => _database.shoppingListItems;
  $ShoppingListItemRecipesTable get _recipes =>
      _database.shoppingListItemRecipes;

  @override
  Stream<List<ShoppingItem>> watchItems(String listId) =>
      (_database.select(_items).join([
              leftOuterJoin(_recipes, _recipes.itemId.equalsExp(_items.id)),
            ])
            ..where(_items.scopeId.equals(listId))
            ..orderBy([
              OrderingTerm.asc(_items.createdAt),
              OrderingTerm.asc(_items.id),
            ]))
          .watch()
          .map(
            (rows) => [
              for (final row in rows)
                shoppingItemOf(
                  row.readTable(_items),
                  row.readTableOrNull(_recipes),
                ),
            ],
          );

  Future<void> _requireRoomFor(String listId, int newItemCount) async {
    final list = await (_database.select(
      _database.shoppingLists,
    )..where((list) => list.id.equals(listId))).getSingleOrNull();
    if (list == null) {
      throw const ShoppingListUnavailableException();
    }
    final count = _items.id.count();
    final existingCount =
        await (_database.selectOnly(_items)
              ..addColumns([count])
              ..where(_items.scopeId.equals(listId)))
            .map((row) => row.read(count)!)
            .getSingle();
    if (existingCount + newItemCount > maxItemsPerList) {
      throw const ShoppingListLimitExceededException(
        ShoppingListLimit.itemsPerList,
      );
    }
  }

  @override
  Future<List<String>> addItems(
    String listId,
    List<NewShoppingItem> items, {
    required String language,
  }) async {
    if (items.isEmpty) {
      return const [];
    }
    final entries = [
      for (final draft in items)
        (link: draft.recipeLink, fields: createFieldsOf(draft, language)),
    ];
    return withShoppingListLimits(
      () => _syncCore.write((transaction) async {
        await _requireRoomFor(listId, entries.length);
        final itemIds = <String>[];
        for (final entry in entries) {
          final itemId = newUuid();
          await transaction.create(
            dataType: _itemType,
            scopeId: listId,
            recordId: itemId,
            fields: entry.fields,
          );
          if (entry.link case final link?) {
            await _database
                .into(_recipes)
                .insert(
                  ShoppingListItemRecipesCompanion.insert(
                    itemId: itemId,
                    recipeId: link.recipeId,
                    recipeName: link.recipeName,
                  ),
                );
          }
          itemIds.add(itemId);
        }
        return itemIds;
      }),
    );
  }
}
