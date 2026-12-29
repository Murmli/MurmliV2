import '../../../../core/database/app_database.dart';
import '../../../../core/identifiers/new_uuid.dart';
import '../../../../core/sync/sync_core.dart';
import '../../../../core/sync/sync_write_transaction.dart';
import '../../models/items/measurement_unit.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/items/recipe_link.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';
import '../../models/writing/held_shopping_write.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../../sync/shopping_list_item_data_type.dart';
import '../../sync/shopping_list_item_fields.dart';
import '../shopping_list_exceptions.dart';
import 'shopping_item_mapping.dart';
import 'shopping_item_repository.dart';
import 'shopping_item_rows.dart';

/// The recipe link is a local row that never reaches the sync core.
class DriftShoppingItemRepository implements ShoppingItemRepository {
  DriftShoppingItemRepository(AppDatabase database, this._syncCore)
    : _rows = ShoppingItemRows(database);

  final ShoppingItemRows _rows;
  final SyncCore _syncCore;

  static const _itemType = ShoppingListItemDataType();

  @override
  Stream<List<ShoppingItem>> watchItems(String listId) =>
      _rows.watchItems(listId);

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
      await _rows.requireListWithRoomFor(listId, entries.length);
      return [
        for (final entry in entries)
          await _createItem(transaction, listId, entry.fields, entry.link),
      ];
    }),
  );

  @override
  Future<void> restoreItems(List<ShoppingItem> items) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      final storedIds = {
        for (final stored in await _rows.readItemsWithRecipes({
          for (final item in items) item.id,
        }))
          stored.id,
      };
      final missingItems = [
        for (final item in items)
          if (!storedIds.contains(item.id)) item,
      ];
      for (final listId in {for (final item in items) item.listId}) {
        await _rows.requireListWithRoomFor(
          listId,
          missingItems.where((item) => item.listId == listId).length,
        );
      }
      for (final item in missingItems) {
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
      await _rows.insertRecipeLink(itemId, link);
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

  @override
  Future<void> updateItem(ShoppingItem original, ShoppingItemEdit edit) =>
      withShoppingListLimits(
        () => _syncCore.write((transaction) async {
          final trimmedName = requireValidItemName(edit.name);
          final roundedQuantity = requireValidQuantity(edit.quantity);
          _requireKnownOrOriginalUnit(edit.unitKey, original.unitKey);
          final stored = await _rows.readItem(original.id);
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
  Future<HeldShoppingWrite> setChecked(
    String itemId, {
    required bool checked,
    Duration? hold,
  }) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      final item = (await _rows.readItemsWithRecipes({itemId})).singleOrNull;
      if (item == null) {
        return const HeldShoppingWrite();
      }
      return HeldShoppingWrite(
        commandIds: [
          await transaction.setFields(
            dataType: _itemType,
            scopeId: item.listId,
            recordId: itemId,
            fields: {shoppingListItemCheckedField: checked},
          ),
        ],
        itemsBefore: [item],
      );
    }, hold: hold),
  );

  @override
  Future<HeldShoppingWrite> deleteItems(
    Iterable<String> itemIds, {
    Duration? hold,
  }) => _deleteKnownItems(itemIds, onlyChecked: false, hold: hold);

  @override
  Future<HeldShoppingWrite> deleteCheckedItems(
    Iterable<String> itemIds, {
    Duration? hold,
  }) => _deleteKnownItems(itemIds, onlyChecked: true, hold: hold);

  Future<HeldShoppingWrite> _deleteKnownItems(
    Iterable<String> itemIds, {
    required bool onlyChecked,
    required Duration? hold,
  }) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      final ids = itemIds.toSet();
      if (ids.isEmpty) {
        return const HeldShoppingWrite();
      }
      final storedById = {
        for (final item in await _rows.readItemsWithRecipes(ids)) item.id: item,
      };
      final commandIds = <String>[];
      final deletedItems = <ShoppingItem>[];
      for (final itemId in ids) {
        if (storedById[itemId] case final item?
            when !onlyChecked || item.checked) {
          commandIds.add(
            await transaction.delete(
              dataType: _itemType,
              scopeId: item.listId,
              recordId: itemId,
            ),
          );
          deletedItems.add(item);
        }
      }
      return HeldShoppingWrite(
        commandIds: commandIds,
        itemsBefore: deletedItems,
      );
    }, hold: hold),
  );

  @override
  Future<bool> withdraw(HeldShoppingWrite held) =>
      _syncCore.withdraw(held.commandIds, (restore) async {
        for (final before in held.itemsBefore) {
          final stored = (await _rows.readItemsWithRecipes({before.id}))
              .singleOrNull;
          if (stored == null) {
            await _rows.requireList(before.listId);
          }
          await restore.restoreRecord(
            dataType: _itemType,
            scopeId: before.listId,
            recordId: before.id,
            fields: recordFieldsOf(before),
          );
          if (before.recipeLink case final link? when stored == null) {
            await _rows.insertRecipeLink(before.id, link);
          }
        }
      });

  @override
  void extendHold(Duration hold) => _syncCore.extendHold(hold);
}
