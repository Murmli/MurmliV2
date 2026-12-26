import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../notes/note_data_type.dart';
import '../notes/note_row.dart';

/// Compares the local database with what an action of the user should have
/// written. Without this, an action the app silently drops would go unnoticed,
/// because neither the database nor the queue shows a trace of it.
class ActionEffects {
  ActionEffects(this._database, {required this.deviceName});

  final AppDatabase _database;
  final String deviceName;

  Future<void> expectListName(String listId, String name) async => expect(
    [
      for (final list in await _database.select(_database.shoppingLists).get())
        if (list.id == listId) list.name,
    ],
    [name],
    reason: '$deviceName: the name of list $listId after writing it',
  );

  Future<void> expectListDeleted(String listId) async => expect(
    [
      for (final list in await _database.select(_database.shoppingLists).get())
        list.id,
    ],
    isNot(contains(listId)),
    reason: '$deviceName: the lists after deleting $listId',
  );

  Future<void> expectItemsAdded(
    List<NewShoppingItem> items, {
    required String listId,
    required Set<String> previousItemIds,
  }) async => expect(
    [
      for (final row in await _readItems())
        if (!previousItemIds.contains(row.id)) _valuesOf(row),
    ],
    unorderedEquals([
      for (final item in items)
        (
          listId: listId,
          name: item.name,
          quantity: item.quantity,
          unit: item.unit?.key,
          category: item.category.key,
          checked: false,
        ),
    ]),
    reason: '$deviceName: the new items after adding to list $listId',
  );

  Future<void> expectItemEdited(String itemId, ShoppingItemEdit edit) async =>
      expect(
        [
          for (final row in await _readItems())
            if (row.id == itemId)
              (
                name: row.name,
                quantity: row.quantity,
                unit: row.unit,
                category: row.category,
              ),
        ],
        [
          (
            name: edit.name,
            quantity: edit.quantity,
            unit: edit.unitKey,
            category: edit.category.key,
          ),
        ],
        reason: '$deviceName: the values of item $itemId after editing it',
      );

  Future<void> expectChecked(String itemId, {required bool checked}) async =>
      expect(
        [
          for (final row in await _readItems())
            if (row.id == itemId) row.checked,
        ],
        [checked],
        reason: '$deviceName: the check mark of item $itemId after setting it',
      );

  Future<void> expectItemsDeleted(List<String> itemIds) async => expect(
    [
      for (final row in await _readItems())
        if (itemIds.contains(row.id)) row.id,
    ],
    isEmpty,
    reason: '$deviceName: the items left after deleting $itemIds',
  );

  /// Expects each of [deletedItems] back under its old id or created anew. The
  /// app refuses the whole undo if one of their lists is gone.
  Future<void> expectDeletionUndone(
    List<ShoppingItem> deletedItems, {
    required Set<String> previousListIds,
    required Set<String> previousItemIds,
  }) async {
    if (!previousListIds.containsAll(deletedItems.map((item) => item.listId))) {
      return;
    }
    final rows = await _readItems();
    final itemIds = {for (final row in rows) row.id};
    final knownItemIds = {
      ...previousItemIds,
      for (final item in deletedItems) item.id,
    };
    expect(
      [
        for (final row in rows)
          if (!knownItemIds.contains(row.id)) _valuesOf(row),
      ],
      unorderedEquals([
        for (final item in deletedItems)
          if (!itemIds.contains(item.id))
            (
              listId: item.listId,
              name: item.name,
              quantity: item.quantity,
              unit: item.unitKey,
              category: item.category.key,
              checked: item.checked,
            ),
      ]),
      reason:
          '$deviceName: the items created anew by undoing a deletion, for '
          'those not back under their old id',
    );
  }

  Future<void> expectCategoryOrder(List<MarketCategory> order) async => expect(
    [
      for (final row
          in await _database.select(_database.shoppingCategoryOrders).get())
        row.categories,
    ],
    [
      [for (final category in order) category.key],
    ],
    reason: '$deviceName: the category order after changing it',
  );

  Future<void> expectCategoryOrderReset() async => expect(
    [
      for (final row
          in await _database.select(_database.shoppingCategoryOrders).get())
        ...row.categories,
    ],
    isEmpty,
    reason: '$deviceName: the category order after resetting it',
  );

  Future<void> expectLanguage(AppLanguage language) async => expect(
    [
      for (final row in await _database.select(_database.accountSettings).get())
        row.language,
    ],
    [language.key],
    reason: '$deviceName: the language of the account after setting it',
  );

  Future<void> expectSendErrorReports(bool sendErrorReports) async => expect(
    [
      for (final row in await _database.select(_database.accountSettings).get())
        row.sendErrorReports,
    ],
    [sendErrorReports],
    reason: '$deviceName: the error reports of the account after setting them',
  );

  Future<void> expectNote(
    String noteId, {
    required String title,
    required NoteStyle style,
  }) async => expect(
    [
      for (final note in await readNotes(_database))
        if (note.id == noteId) (title: note.title, style: note.style),
    ],
    [(title: title, style: style)],
    reason: '$deviceName: the values of note $noteId after writing it',
  );

  Future<void> expectNoteDeleted(String noteId) async => expect(
    [for (final note in await readNotes(_database)) note.id],
    isNot(contains(noteId)),
    reason: '$deviceName: the notes after deleting $noteId',
  );

  Future<List<ShoppingListItemRow>> _readItems() =>
      _database.select(_database.shoppingListItems).get();
}

({
  String listId,
  String name,
  double? quantity,
  String? unit,
  String category,
  bool checked,
})
_valuesOf(ShoppingListItemRow row) => (
  listId: row.scopeId,
  name: row.name,
  quantity: row.quantity,
  unit: row.unit,
  category: row.category,
  checked: row.checked,
);
