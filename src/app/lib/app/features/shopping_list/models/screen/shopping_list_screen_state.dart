import 'package:dart_mappable/dart_mappable.dart';

import '../categories/market_category.dart';
import '../categories/shopping_category_group.dart';
import '../items/shopping_item.dart';

part 'shopping_list_screen_state.mapper.dart';

@MappableClass()
sealed class ShoppingListScreenState with ShoppingListScreenStateMappable {
  const ShoppingListScreenState();

  const factory ShoppingListScreenState.loading() = ShoppingListScreenLoading;

  const factory ShoppingListScreenState.noList() = ShoppingListScreenNoList;

  const factory ShoppingListScreenState.opened({
    required String listId,
    required String name,
    required bool isOwned,
    required bool isShared,
    required List<ShoppingCategoryGroup> groups,
    required List<ShoppingItem> checkedItems,
    required bool checkedExpanded,
    required Set<MarketCategory> collapsedCategories,
    required int openItemCount,
    required int checkedItemCount,
  }) = ShoppingListScreenOpened;
}

@MappableClass()
final class ShoppingListScreenLoading extends ShoppingListScreenState
    with ShoppingListScreenLoadingMappable {
  const ShoppingListScreenLoading();
}

@MappableClass()
final class ShoppingListScreenNoList extends ShoppingListScreenState
    with ShoppingListScreenNoListMappable {
  const ShoppingListScreenNoList();
}

@MappableClass()
final class ShoppingListScreenOpened extends ShoppingListScreenState
    with ShoppingListScreenOpenedMappable {
  const ShoppingListScreenOpened({
    required this.listId,
    required this.name,
    required this.isOwned,
    required this.isShared,
    required this.groups,
    required this.checkedItems,
    required this.checkedExpanded,
    required this.collapsedCategories,
    required this.openItemCount,
    required this.checkedItemCount,
  });

  final String listId;

  /// Empty for an unnamed list; views substitute the localized default name.
  final String name;
  final bool isOwned;
  final bool isShared;
  final List<ShoppingCategoryGroup> groups;
  final List<ShoppingItem> checkedItems;
  final bool checkedExpanded;
  final Set<MarketCategory> collapsedCategories;
  final int openItemCount;
  final int checkedItemCount;

  int get totalItemCount => openItemCount + checkedItemCount;
}
