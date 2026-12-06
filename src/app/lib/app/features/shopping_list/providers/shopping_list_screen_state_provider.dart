import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/shopping_list_projection.dart';
import '../models/shopping_list_screen_state.dart';
import 'checked_section_expanded_provider.dart';
import 'opened_shopping_list_provider.dart';
import 'ready_shopping_lists_provider.dart';
import 'shopping_category_order_provider.dart';
import 'shopping_items_provider.dart';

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
  );
}
