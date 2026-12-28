import 'package:dart_mappable/dart_mappable.dart';

part 'vanished_shopping_list.mapper.dart';

@MappableClass()
class VanishedShoppingList with VanishedShoppingListMappable {
  const VanishedShoppingList({
    required this.listId,
    required this.listName,
    this.isShown = false,
  });

  final String listId;

  /// Empty for an unnamed list, the view substitutes the localized default.
  final String listName;

  /// Whether the list switcher has shown it, so it does not open again for it.
  final bool isShown;
}
