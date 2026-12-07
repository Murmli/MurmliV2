import '../../models/items/new_shopping_item.dart';

abstract interface class ShoppingItemParser {
  Future<List<NewShoppingItem>> parse(String text, {required String language});
}
