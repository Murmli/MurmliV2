import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/models/writing/held_shopping_write.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/deletion_undo_queue_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/held_checked_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_actions_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'simulated_device.dart';

/// The held checks and deletions a user can take back. The providers of the app
/// keep them and drop them with the opened list, the account and the process.
/// The timers of the interface are replaced by [forgetExpired].
class ShoppingUndo {
  ShoppingUndo(this._device);

  final SimulatedDevice _device;
  DateTime? _checksEnd;
  DateTime? _deletionsEnd;

  Set<String> get heldItemIds => _device.incarnation.run(
    () => _device.incarnation.container
        .read(heldCheckedItemsProvider)
        .keys
        .toSet(),
  );

  HeldShoppingWrite get deletions => _device.incarnation.run(
    () => _device.incarnation.container.read(deletionUndoQueueProvider),
  );

  /// Until the device sends its held commands, null when it holds none.
  Duration? get remainingHold => _device.incarnation.run(
    () => _device.incarnation.container
        .read(syncCoreProvider)
        .heldCommandsRemaining(),
  );

  /// Has to run after every advance of the clock, before the next action.
  void forgetExpired() => _device.incarnation.run(() {
    final container = _device.incarnation.container;
    if (_hasPassed(_checksEnd)) {
      _checksEnd = null;
      container.read(heldCheckedItemsProvider.notifier).releaseAll();
    }
    if (_hasPassed(_deletionsEnd)) {
      _deletionsEnd = null;
      container.read(deletionUndoQueueProvider.notifier).takeAll();
    }
  });

  bool _hasPassed(DateTime? end) =>
      end != null && !_device.clock.now.isBefore(end);

  Future<void> checkHeld(String itemId) async {
    _restartChecks();
    await _device.write('checking the item', (container) async {
      final heldItems = container.read(heldCheckedItemsProvider.notifier)
        ..hold(itemId);
      final result = await container
          .read(shoppingItemActionsProvider)
          .checkHeld(itemId);
      if (result case ShoppingWritten(:final held?)) {
        heldItems.attachCheck(itemId, held);
      }
      return result;
    });
    await _device.settle();
  }

  Future<void> takeBackCheck(String itemId) async {
    _restartChecks();
    final heldCheck = _device.incarnation.run(
      () =>
          _device.incarnation.container.read(heldCheckedItemsProvider)[itemId],
    );
    await _device.write('taking back the check mark', (container) async {
      final result = await container
          .read(shoppingItemActionsProvider)
          .uncheck(itemId, heldCheck: heldCheck);
      container.read(heldCheckedItemsProvider.notifier).release(itemId);
      return result;
    });
    await _device.settleAfterWithdrawal(heldCheck?.commandIds ?? const []);
  }

  /// Without this, an item unchecked without its held check would still offer
  /// to take that check back.
  void forgetCheck(String itemId) => _device.incarnation.run(
    () => _device.incarnation.container
        .read(heldCheckedItemsProvider.notifier)
        .release(itemId),
  );

  void _restartChecks() =>
      _checksEnd = _device.clock.now.add(checkedItemHoldDuration);

  Future<void> deleteItem(String itemId, {required Duration offer}) =>
      _delete(offer, (actions, hold) => actions.delete([itemId], hold: hold));

  Future<void> deleteCheckedItems(
    List<String> itemIds, {
    required Duration offer,
  }) => _delete(
    offer,
    (actions, hold) => actions.deleteChecked(itemIds, hold: hold),
  );

  Future<void> _delete(
    Duration offer,
    Future<ShoppingWriteResult> Function(
      ShoppingItemActions actions,
      Duration hold,
    )
    delete,
  ) async {
    await _device.write('deleting the items', (container) async {
      final result = await delete(
        container.read(shoppingItemActionsProvider),
        deletionCommandHold(offer),
      );
      if (result case ShoppingWritten(:final held?)) {
        container.read(deletionUndoQueueProvider.notifier).add(held);
        _deletionsEnd = _device.clock.now.add(offer);
      }
      return result;
    });
    await _device.settle();
  }

  Future<void> undoDeletions() async {
    final (undo, result) = await _device.perform((container) async {
      final undo = container.read(deletionUndoQueueProvider.notifier).takeAll();
      return (
        undo,
        await container
            .read(shoppingItemActionsProvider)
            .restore(undo.itemsBefore, heldDeletion: undo),
      );
    });
    final isListGone =
        result is ShoppingListUnavailable &&
        await _isListMissing({
          for (final item in undo.itemsBefore) item.listId,
        });
    if (result is! ShoppingWritten && !isListGone) {
      fail('${_device.name}: undoing the deletion ended with $result');
    }
    await _device.settleAfterWithdrawal(undo.commandIds);
  }

  Future<bool> _isListMissing(Set<String> listIds) async {
    final database = _device.database;
    final localListIds = {
      for (final list in await database.select(database.shoppingLists).get())
        list.id,
    };
    return !localListIds.containsAll(listIds);
  }
}
