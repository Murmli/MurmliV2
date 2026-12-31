import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../data/items/shopping_item_repository.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';
import '../../models/writing/held_shopping_write.dart';
import '../../models/writing/shopping_write_holds.dart';
import '../../models/writing/shopping_write_result.dart';
import '../shopping_write_guard.dart';
import 'shopping_item_repository_provider.dart';

part 'shopping_item_actions_provider.g.dart';

class ShoppingItemActions {
  const ShoppingItemActions(this._repository);

  final ShoppingItemRepository _repository;

  Future<ShoppingWriteResult> setChecked(
    String itemId, {
    required bool checked,
  }) => guardShoppingWrite(
    () => _repository.setChecked(itemId, checked: checked),
  );

  /// Checks the item with the command held while the item stays in its open
  /// group; the result carries what [uncheck] takes back.
  Future<ShoppingWriteResult> checkHeld(String itemId) =>
      guardHeldShoppingWrite(
        () => _repository.setChecked(
          itemId,
          checked: true,
          hold: checkCommandHold,
        ),
      );

  /// Withdraws [heldCheck] while the server has not seen it and restarts the
  /// hold of the other held checks, otherwise unchecks the item with a new
  /// command.
  Future<ShoppingWriteResult> uncheck(
    String itemId, {
    HeldShoppingWrite? heldCheck,
  }) => guardShoppingWrite(() async {
    if (heldCheck != null && await _repository.withdraw(heldCheck)) {
      _repository.extendHold(checkCommandHold);
      return;
    }
    await _repository.setChecked(itemId, checked: false);
  });

  Future<ShoppingWriteResult> update(
    ShoppingItem original,
    ShoppingItemEdit edit,
  ) => guardShoppingWrite(() => _repository.updateItem(original, edit));

  /// With [hold], the result carries what [restore] takes back.
  Future<ShoppingWriteResult> delete(
    Iterable<String> itemIds, {
    Duration? hold,
  }) => _guardDeletion(
    () => _repository.deleteItems(itemIds, hold: hold),
    hold: hold,
  );

  /// Like [delete], only for items still checked when the write runs.
  Future<ShoppingWriteResult> deleteChecked(
    Iterable<String> itemIds, {
    Duration? hold,
  }) => _guardDeletion(
    () => _repository.deleteCheckedItems(itemIds, hold: hold),
    hold: hold,
  );

  /// Withdraws [heldDeletion], item by item if that is refused for all
  /// together, which brings the items back with their ids, and creates those
  /// of [items] it could not withdraw again as new items.
  Future<ShoppingWriteResult> restore(
    List<ShoppingItem> items, {
    HeldShoppingWrite? heldDeletion,
  }) => guardShoppingWrite(() async {
    if (heldDeletion != null && await _repository.withdraw(heldDeletion)) {
      return;
    }
    final withdrawnIds = {
      for (final deletion
          in heldDeletion?.splitByItem() ?? const <HeldShoppingWrite>[])
        if (await _repository.withdraw(deletion))
          deletion.itemsBefore.single.id,
    };
    final missingItems = [
      for (final item in items)
        if (!withdrawnIds.contains(item.id)) item,
    ];
    if (missingItems.isNotEmpty) {
      await _repository.restoreItems(
        missingItems,
        rawItemIds: heldDeletion?.rawItemIds ?? const {},
      );
    }
  });

  Future<ShoppingWriteResult> _guardDeletion(
    Future<HeldShoppingWrite> Function() delete, {
    required Duration? hold,
  }) => hold == null
      ? guardShoppingWrite(delete)
      : guardHeldShoppingWrite(delete);
}

@Riverpod(keepAlive: true)
ShoppingItemActions shoppingItemActions(Ref ref) =>
    ShoppingItemActions(ref.watch(shoppingItemRepositoryProvider));
