import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/screen/shopping_list_projection.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../categories/shopping_category_order_provider.dart';
import '../items/held_checked_items_provider.dart';
import '../items/shopping_items_provider.dart';
import '../lists/opened_shopping_list_provider.dart';
import '../lists/ready_shopping_lists_provider.dart';
import 'checked_section_expanded_provider.dart';
import 'collapsed_shopping_categories_provider.dart';

part 'shopping_list_screen_state_provider.g.dart';

@riverpod
ShoppingListScreenState shoppingListScreenState(Ref ref) {
  final listId = ref.watch(
    openedShoppingListProvider.select((state) => state.listId),
  );
  return buildShoppingListScreenState(
    lists: ref.watch(readyShoppingListsProvider),
    openedListId: listId,
    items: listId == null
        ? null
        : ref.watch(shoppingItemsProvider(listId)).value,
    categoryOrder: ref.watch(shoppingCategoryOrderProvider).value,
    checkedExpanded: ref.watch(checkedSectionExpandedProvider),
    collapsedCategories: ref.watch(collapsedShoppingCategoriesProvider),
    heldItemIds: ref.watch(heldCheckedItemsProvider).keys.toSet(),
  );
}
