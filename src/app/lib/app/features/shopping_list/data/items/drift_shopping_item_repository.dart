import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/identifiers/new_uuid.dart';
import '../../../../core/sync/sync_core.dart';
import '../../../../core/sync/sync_write_transaction.dart';
import '../../models/items/measurement_unit.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/items/recipe_link.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../../sync/shopping_list_item_data_type.dart';
import '../shopping_list_exceptions.dart';
import 'shopping_item_mapping.dart';
import 'shopping_item_repository.dart';

/// The recipe link is a local row that never reaches the sync core.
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

  Future<void> _requireListWithRoomFor(String listId, int newItemCount) async {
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
  }) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      if (items.isEmpty) {
        return const [];
      }
      final entries = [
        for (final draft in items)
          (link: draft.recipeLink, fields: createFieldsOf(draft, language)),
      ];
      await _requireListWithRoomFor(listId, entries.length);
      return [
        for (final entry in entries)
          await _createItem(transaction, listId, entry.fields, entry.link),
      ];
    }),
  );

  @override
  Future<void> restoreItems(List<ShoppingItem> items) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      for (final listId in {for (final item in items) item.listId}) {
        await _requireListWithRoomFor(
          listId,
          items.where((item) => item.listId == listId).length,
        );
      }
      for (final item in items) {
        await _createItem(
          transaction,
          item.listId,
          restoredFieldsOf(item),
          item.recipeLink,
        );
      }
    }),
  );

  Future<String> _createItem(
    SyncWriteTransaction transaction,
    String listId,
    Map<String, Object?> fields,
    RecipeLink? link,
  ) async {
    final itemId = newUuid();
    await transaction.create(
      dataType: _itemType,
      scopeId: listId,
      recordId: itemId,
      fields: fields,
    );
    if (link != null) {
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
    return itemId;
  }

  /// An unknown unit key is admitted only when it is the one the editor started
  /// with, which a quantity-only edit hands back unchanged so a unit of a newer
  /// catalog stays.
  static void _requireKnownOrOriginalUnit(
    String? unitKey,
    String? originalUnitKey,
  ) {
    if (unitKey != null &&
        unitKey != originalUnitKey &&
        MeasurementUnit.fromKey(unitKey) == null) {
      throw const ShoppingListLimitExceededException(
        ShoppingListLimit.invalidValue,
      );
    }
  }

  Future<ShoppingListItemRow?> _readItem(String itemId) => (_database.select(
    _items,
  )..where((item) => item.id.equals(itemId))).getSingleOrNull();

  @override
  Future<void> updateItem(ShoppingItem original, ShoppingItemEdit edit) =>
      withShoppingListLimits(
        () => _syncCore.write((transaction) async {
          final trimmedName = requireValidItemName(edit.name);
          final roundedQuantity = requireValidQuantity(edit.quantity);
          _requireKnownOrOriginalUnit(edit.unitKey, original.unitKey);
          final stored = await _readItem(original.id);
          if (stored == null) {
            return;
          }
          final fields = changedFieldsOf(
            stored,
            original,
            name: trimmedName,
            quantity: roundedQuantity,
            unitKey: edit.unitKey,
            category: edit.category,
          );
          if (fields.isEmpty) {
            return;
          }
          await transaction.setFields(
            dataType: _itemType,
            scopeId: stored.scopeId,
            recordId: original.id,
            fields: fields,
          );
        }),
      );

  @override
  Future<void> setChecked(String itemId, {required bool checked}) =>
      withShoppingListLimits(
        () => _syncCore.write((transaction) async {
          final stored = await _readItem(itemId);
          if (stored == null) {
            return;
          }
          await transaction.setFields(
            dataType: _itemType,
            scopeId: stored.scopeId,
            recordId: itemId,
            fields: {'checked': checked},
          );
        }),
      );

  @override
  Future<void> deleteItems(Iterable<String> itemIds) =>
      _deleteKnownItems(itemIds, onlyChecked: false);

  @override
  Future<void> deleteCheckedItems(Iterable<String> itemIds) =>
      _deleteKnownItems(itemIds, onlyChecked: true);

  Future<void> _deleteKnownItems(
    Iterable<String> itemIds, {
    required bool onlyChecked,
  }) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      final ids = itemIds.toSet();
      if (ids.isEmpty) {
        return;
      }
      final stored = await (_database.select(
        _items,
      )..where((item) => item.id.isIn(ids))).get();
      final storedById = {for (final item in stored) item.id: item};
      for (final itemId in ids) {
        if (storedById[itemId] case final item?
            when !onlyChecked || item.checked) {
          await transaction.delete(
            dataType: _itemType,
            scopeId: item.scopeId,
            recordId: itemId,
          );
        }
      }
    }),
  );
}
