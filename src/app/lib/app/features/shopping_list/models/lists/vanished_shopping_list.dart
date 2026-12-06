import 'package:dart_mappable/dart_mappable.dart';

part 'vanished_shopping_list.mapper.dart';

@MappableClass()
class VanishedShoppingList with VanishedShoppingListMappable {
  const VanishedShoppingList({required this.listId, required this.listName});

  final String listId;

  /// Empty for an unnamed list, the view substitutes the localized default.
  final String listName;
}
