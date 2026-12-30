import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/writing/held_shopping_write.dart';
import '../lists/opened_shopping_list_provider.dart';

part 'deletion_undo_queue_provider.g.dart';

/// The deletions that the user can still undo together, with the items they
/// removed. Those of raw items may already have been sent.
@Riverpod(keepAlive: true)
class DeletionUndoQueue extends _$DeletionUndoQueue {
  @override
  HeldShoppingWrite build() {
    ref.watch(openedShoppingListProvider.select((state) => state.listId));
    return const HeldShoppingWrite();
  }

  /// Returns the whole queue as of this call, which [clearIfLatest] later
  /// recognises.
  HeldShoppingWrite add(HeldShoppingWrite deletion) =>
      state = state.join(deletion);

  /// Clears the queue only while it is still exactly [undo], so the offer of
  /// an older deletion that a newer one replaced leaves the queue alone.
  void clearIfLatest(HeldShoppingWrite undo) {
    if (identical(state, undo)) {
      state = const HeldShoppingWrite();
    }
  }

  HeldShoppingWrite takeAll() {
    final undo = state;
    state = const HeldShoppingWrite();
    return undo;
  }
}
