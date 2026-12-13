import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/items/shopping_item.dart';
import '../lists/opened_shopping_list_provider.dart';

part 'deletion_undo_queue_provider.g.dart';

/// Deleted items that the user can still restore together.
@Riverpod(keepAlive: true)
class DeletionUndoQueue extends _$DeletionUndoQueue {
  @override
  List<ShoppingItem> build() {
    ref.watch(openedShoppingListProvider.select((state) => state.listId));
    return const [];
  }

  /// Returns the whole queue as of this call, which [clearIfLatest] later
  /// recognises.
  List<ShoppingItem> add(Iterable<ShoppingItem> items) =>
      state = [...state, ...items];

  /// Clears the queue only while it is still exactly [items], so the offer of
  /// an older deletion that a newer one replaced leaves the queue alone.
  void clearIfLatest(List<ShoppingItem> items) {
    if (identical(state, items)) {
      state = const [];
    }
  }

  List<ShoppingItem> takeAll() {
    final items = state;
    state = const [];
    return items;
  }
}
