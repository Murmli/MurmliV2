import 'package:dart_mappable/dart_mappable.dart';

import '../writing/shopping_limits.dart';
import 'shopping_list_summary.dart';

part 'shopping_list_choices.mapper.dart';

@MappableClass()
class ShoppingListChoices with ShoppingListChoicesMappable {
  const ShoppingListChoices({
    required this.lists,
    required this.openedListId,
    required this.canCreateList,
  });

  final List<ShoppingListSummary> lists;
  final String? openedListId;
  final bool canCreateList;
}

ShoppingListChoices buildShoppingListChoices(
  List<ShoppingListSummary> lists,
  String? openedListId,
) => ShoppingListChoices(
  lists: lists,
  openedListId: openedListId,
  canCreateList:
      lists.where((list) => list.isOwned).length < maxOwnListsPerAccount,
);
