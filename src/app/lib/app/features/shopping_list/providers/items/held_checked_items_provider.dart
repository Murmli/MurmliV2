import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/writing/held_shopping_write.dart';
import '../lists/opened_shopping_list_provider.dart';

part 'held_checked_items_provider.g.dart';

/// Items the user just checked that stay in their open group until the screen
/// releases them, each with its held check once written.
@riverpod
class HeldCheckedItems extends _$HeldCheckedItems {
  @override
  Map<String, HeldShoppingWrite?> build() {
    ref.watch(openedShoppingListProvider.select((state) => state.listId));
    return const {};
  }

  void hold(String itemId) => state = {...state, itemId: null};

  /// Keeps [check] only for an item that is still held.
  void attachCheck(String itemId, HeldShoppingWrite check) {
    if (state.containsKey(itemId)) {
      state = {...state, itemId: check};
    }
  }

  void release(String itemId) => state = {...state}..remove(itemId);

  void releaseAll() => state = const {};
}
