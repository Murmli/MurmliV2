import '../models/new_shopping_item.dart';
import '../models/shopping_item.dart';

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
}
