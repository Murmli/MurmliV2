import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/lists/shopping_list_choices.dart';
import 'opened_shopping_list_provider.dart';
import 'ready_shopping_lists_provider.dart';

part 'shopping_list_choices_provider.g.dart';

@riverpod
ShoppingListChoices? shoppingListChoices(Ref ref) {
  final lists = ref.watch(readyShoppingListsProvider);
  final openedListId = ref.watch(
    openedShoppingListProvider.select((state) => state.listId),
  );
  return lists == null ? null : buildShoppingListChoices(lists, openedListId);
}
