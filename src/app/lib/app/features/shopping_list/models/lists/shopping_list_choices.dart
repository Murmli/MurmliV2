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
    required this.isAtOwnListLimit,
  });

  final List<ShoppingListSummary> lists;
  final String? openedListId;
  final bool canCreateList;
  final bool isAtOwnListLimit;
}

ShoppingListChoices buildShoppingListChoices(
  List<ShoppingListSummary> lists,
  String? openedListId,
) {
  final isAtOwnListLimit =
      lists.where((list) => list.isOwned).length >= maxOwnListsPerAccount;
  return ShoppingListChoices(
    lists: lists,
    openedListId: openedListId,
    canCreateList: !isAtOwnListLimit,
    isAtOwnListLimit: isAtOwnListLimit,
  );
}
