import 'package:app/app/core/database/app_database.dart';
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

  /// Returns false if the app refused it because the account may not write.
  Future<bool> checkHeld(String itemId) {
    _restartChecks();
    return _device.changes.run('checking the item', (container) async {
      final heldItems = container.read(heldCheckedItemsProvider.notifier)
        ..hold(itemId);
      final result = await container
          .read(shoppingItemActionsProvider)
          .checkHeld(itemId);
      if (result is! ShoppingWritten) {
        heldItems.release(itemId);
      } else if (result.held case final held?) {
        heldItems.attachCheck(itemId, held);
      }
      return result;
    });
  }

  /// Returns false if the app refused it because the account may not write.
  Future<bool> takeBackCheck(String itemId) async {
    _restartChecks();
    final heldCheck = _device.incarnation.run(
      () =>
          _device.incarnation.container.read(heldCheckedItemsProvider)[itemId],
    );
    final isTakenBack = await _device.changes.takeBack(
      'taking back the check mark',
      heldCheck ?? const HeldShoppingWrite(),
      (container) async {
        final result = await container
            .read(shoppingItemActionsProvider)
            .uncheck(itemId, heldCheck: heldCheck);
        container.read(heldCheckedItemsProvider.notifier).release(itemId);
        return result;
      },
    );
    if (!isTakenBack) {
      final item = await _readItem(itemId);
      if (item?.checked != true) {
        fail(
          '${_device.name}: the app refused to take back the check mark of item '
          '$itemId, which is no longer checked',
        );
      }
    }
    return isTakenBack;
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

  /// Returns false if the app refused it because the account may not write.
  Future<bool> deleteItem(String itemId, {required Duration offer}) =>
      _delete(offer, (actions, hold) => actions.delete([itemId], hold: hold));

  /// Returns false if the app refused it because the account may not write.
  Future<bool> deleteCheckedItems(
    List<String> itemIds, {
    required Duration offer,
  }) => _delete(
    offer,
    (actions, hold) => actions.deleteChecked(itemIds, hold: hold),
  );

  Future<bool> _delete(
    Duration offer,
    Future<ShoppingWriteResult> Function(
      ShoppingItemActions actions,
      Duration hold,
    )
    delete,
  ) => _device.changes.run('deleting the items', (container) async {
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

  /// Returns false if the app refused it because the account may not write,
  /// which leaves at least one item missing. The offer is used up either way.
  Future<bool> undoDeletions() async {
    final undo = deletions;
    final isUndone = await _device.changes.takeBack(
      'undoing the deletion',
      undo,
      (container) {
        container.read(deletionUndoQueueProvider.notifier).takeAll();
        return container
            .read(shoppingItemActionsProvider)
            .restore(undo.itemsBefore, heldDeletion: undo);
      },
    );
    if (!isUndone) {
      final items = [
        for (final item in undo.itemsBefore) await _readItem(item.id),
      ];
      if (!items.contains(null)) {
        fail(
          '${_device.name}: the app refused to undo the deletion although every '
          'item is back',
        );
      }
    }
    return isUndone;
  }

  Future<ShoppingListItemRow?> _readItem(String itemId) {
    final database = _device.database;
    return (database.select(
      database.shoppingListItems,
    )..where((item) => item.id.equals(itemId))).getSingleOrNull();
  }
}
