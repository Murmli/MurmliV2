import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../models/items/ai_pending_items.dart';
import '../../models/items/recipe_link.dart';
import '../../models/items/shopping_item.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../shopping_list_exceptions.dart';
import 'shopping_item_mapping.dart';

/// Reads and checks the local rows of items for the item repository. The
/// only row it writes is the recipe link, which never reaches the sync core.
class ShoppingItemRows {
  ShoppingItemRows(this._database);

  final AppDatabase _database;

  $ShoppingListItemsTable get _items => _database.shoppingListItems;
  $ShoppingListItemRecipesTable get _recipes =>
      _database.shoppingListItemRecipes;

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

  Stream<AiPendingItems> watchAiPendingItems() {
    final states = _database.syncStates;
    final query = _database.selectOnly(_items).join([crossJoin(states)])
      ..addColumns([states.accountId, _items.id, _items.aiPending]);
    return query.watch().map(
      (rows) => (
        accountId: rows.firstOrNull?.read(states.accountId),
        pendingIds: {
          for (final row in rows)
            if (row.read(_items.aiPending)!) row.read(_items.id)!,
        },
        settledIds: {
          for (final row in rows)
            if (!row.read(_items.aiPending)!) row.read(_items.id)!,
        },
      ),
    );
  }

  Future<void> requireList(String listId) async {
    final list = await (_database.select(
      _database.shoppingLists,
    )..where((list) => list.id.equals(listId))).getSingleOrNull();
    if (list == null) {
      throw const ShoppingListUnavailableException();
    }
  }

  Future<void> requireListWithRoomFor(String listId, int newItemCount) async {
    await requireList(listId);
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

  Future<void> insertRecipeLink(String itemId, RecipeLink link) => _database
      .into(_recipes)
      .insert(
        ShoppingListItemRecipesCompanion.insert(
          itemId: itemId,
          recipeId: link.recipeId,
          recipeName: link.recipeName,
        ),
      );

  Future<ShoppingListItemRow?> readItem(String itemId) => (_database.select(
    _items,
  )..where((item) => item.id.equals(itemId))).getSingleOrNull();

  Future<List<ShoppingItem>> readItemsWithRecipes(Set<String> itemIds) async {
    final rows = await (_database.select(_items).join([
      leftOuterJoin(_recipes, _recipes.itemId.equalsExp(_items.id)),
    ])..where(_items.id.isIn(itemIds))).get();
    return [
      for (final row in rows)
        shoppingItemOf(row.readTable(_items), row.readTableOrNull(_recipes)),
    ];
  }
}
