import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/items/deletion_undo.dart';
import '../../models/items/shopping_item.dart';
import '../../models/writing/held_shopping_write.dart';
import '../lists/opened_shopping_list_provider.dart';

part 'deletion_undo_queue_provider.g.dart';

/// Deleted items that the user can still restore together.
@Riverpod(keepAlive: true)
class DeletionUndoQueue extends _$DeletionUndoQueue {
  @override
  DeletionUndo build() {
    ref.watch(openedShoppingListProvider.select((state) => state.listId));
    return const DeletionUndo();
  }

  /// Returns the whole queue as of this call, which [clearIfLatest] later
  /// recognises.
  DeletionUndo add(Iterable<ShoppingItem> items, HeldShoppingWrite deletion) =>
      state = DeletionUndo(
        items: [...state.items, ...items],
        heldDeletion: state.heldDeletion.join(deletion),
      );

  /// Clears the queue only while it is still exactly [undo], so the offer of
  /// an older deletion that a newer one replaced leaves the queue alone.
  void clearIfLatest(DeletionUndo undo) {
    if (identical(state, undo)) {
      state = const DeletionUndo();
    }
  }

  DeletionUndo takeAll() {
    final undo = state;
    state = const DeletionUndo();
    return undo;
  }
}
