import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../lists/opened_shopping_list_provider.dart';

part 'held_checked_items_provider.g.dart';

/// Ids of items the user just checked that stay in their open group until the
/// screen releases them.
@riverpod
class HeldCheckedItems extends _$HeldCheckedItems {
  @override
  Set<String> build() {
    ref.watch(openedShoppingListProvider.select((state) => state.listId));
    return const {};
  }

  void hold(String itemId) => state = {...state, itemId};

  void release(String itemId) => state = state.difference({itemId});

  void releaseAll() => state = const {};
}
