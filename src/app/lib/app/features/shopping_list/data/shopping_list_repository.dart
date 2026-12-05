import '../models/shopping_list.dart';

abstract interface class ShoppingListRepository {
  Stream<ShoppingList?> watchList(String listId);

  Future<String> createList(String name);
}
