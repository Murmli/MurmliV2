import '../models/shopping_list.dart';
import '../models/shopping_list_summary.dart';

abstract interface class ShoppingListRepository {
  Stream<List<ShoppingListSummary>> watchLists();

  Stream<ShoppingList?> watchList(String listId);

  Future<String> createList(String name);
}
