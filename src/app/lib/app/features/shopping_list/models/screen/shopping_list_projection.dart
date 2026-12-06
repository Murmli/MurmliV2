import '../categories/market_category.dart';
import '../categories/shopping_category_group.dart';
import '../items/shopping_item.dart';
import '../lists/shopping_list_summary.dart';
import 'shopping_list_screen_state.dart';

ShoppingListScreenState buildShoppingListScreenState({
  required List<ShoppingListSummary>? lists,
  required String? openedListId,
  required List<ShoppingItem>? items,
  required List<MarketCategory>? categoryOrder,
  required bool checkedExpanded,
}) {
  if (lists == null) {
    return const ShoppingListScreenLoading();
  }
  if (lists.isEmpty) {
    return const ShoppingListScreenNoList();
  }
  final opened = lists.where((list) => list.id == openedListId).firstOrNull;
  if (opened == null || items == null || categoryOrder == null) {
    return const ShoppingListScreenLoading();
  }
  final openItems = [
    for (final item in items)
      if (!item.checked) item,
  ];
  final checkedItems = [
    for (final item in items)
      if (item.checked) item,
  ]..sort(_latestChangeFirst);
  return ShoppingListScreenOpened(
    listId: opened.id,
    name: opened.name,
    isOwned: opened.isOwned,
    groups: [
      for (final category in categoryOrder)
        if (openItems.where((item) => item.category == category).toList()
            case final categoryItems when categoryItems.isNotEmpty)
          ShoppingCategoryGroup(category: category, items: categoryItems),
    ],
    checkedItems: checkedItems,
    checkedExpanded: checkedExpanded,
    openItemCount: openItems.length,
    checkedItemCount: checkedItems.length,
  );
}

int _latestChangeFirst(ShoppingItem first, ShoppingItem second) {
  final byChangedAt = second.changedAt.compareTo(first.changedAt);
  return byChangedAt != 0 ? byChangedAt : first.id.compareTo(second.id);
}
