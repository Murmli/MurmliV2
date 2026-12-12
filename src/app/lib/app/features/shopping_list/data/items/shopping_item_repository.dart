import '../../../../core/sync/sync_core.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, ahead of any
/// check of its input and without any change.
abstract interface class ShoppingItemRepository {
  Stream<List<ShoppingItem>> watchItems(String listId);

  /// Adds every draft as its own item in one atomic write and returns the new
  /// ids in the order of [items]. Nothing is written when one draft or the
  /// limit of items per list is violated.
  Future<List<String>> addItems(
    String listId,
    List<NewShoppingItem> items, {
    required String language,
  });

  /// Creates every item again as a new item with a new id and its values,
  /// recipe link included, in one atomic write; a deleted item never comes
  /// back under its old id. Nothing is written when one list is missing or
  /// would exceed its limit of items.
  Future<void> restoreItems(List<ShoppingItem> items);

  /// Applies the groups [edit] changes against [original], the item the editor
  /// started from, onto the item as stored when the write runs, each only when
  /// it then differs from the stored one: a group changed elsewhere meanwhile
  /// stays unless the user changed it too. Quantity and unit travel together as
  /// the editor shows them. An unknown unit key passes only when the edit
  /// leaves the unit as it started. Does nothing for an item that does not
  /// exist locally.
  Future<void> updateItem(ShoppingItem original, ShoppingItemEdit edit);

  Future<void> setChecked(String itemId, {required bool checked});

  /// Queues one delete for every id the device knows and skips the others.
  Future<void> deleteItems(Iterable<String> itemIds);

  /// Like [deleteItems], but only for items that are still checked when the
  /// write runs; the other ids are skipped.
  Future<void> deleteCheckedItems(Iterable<String> itemIds);
}
