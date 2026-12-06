import '../../../../core/sync/sync_core.dart';
import '../../models/categories/market_category.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/items/shopping_item.dart';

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

  /// Sends only the groups that differ from the stored item. [unitKey] is
  /// [ShoppingItem.unitKey] when the user left the unit alone, the key of a
  /// chosen unit, or `null` for an explicitly chosen no unit. Does nothing
  /// for an item that does not exist locally.
  Future<void> updateItem(
    String itemId, {
    required String name,
    required double? quantity,
    required String? unitKey,
    required MarketCategory category,
  });

  Future<void> setChecked(String itemId, {required bool checked});

  /// Queues one delete for every id the device knows and skips the others.
  Future<void> deleteItems(Iterable<String> itemIds);

  /// Like [deleteItems], but only for items that are still checked when the
  /// write runs; the other ids are skipped.
  Future<void> deleteCheckedItems(Iterable<String> itemIds);
}
