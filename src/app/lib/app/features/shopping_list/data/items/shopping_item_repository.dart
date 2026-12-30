import '../../../../core/sync/sync_core.dart';
import '../../models/items/ai_pending_items.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';
import '../../models/writing/held_shopping_write.dart';
import '../shopping_list_exceptions.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, ahead of any
/// check of its input and without any change.
abstract interface class ShoppingItemRepository {
  Stream<List<ShoppingItem>> watchItems(String listId);

  /// Covers every list on the device, also those that are not opened.
  Stream<AiPendingItems> watchAiPendingItems();

  /// Adds every draft as its own item in one atomic write and returns the new
  /// ids in the order of [items]. Nothing is written when one draft or the
  /// limit of items per list is violated.
  Future<List<String>> addItems(
    String listId,
    List<NewShoppingItem> items, {
    required String language,
  });

  /// Creates the items that are no longer there as new items with a new id
  /// and their values, recipe link included, in one atomic write; a deleted
  /// item never comes back under its old id. Nothing is written when one list
  /// is missing or would exceed its limit of items. The server refines those
  /// named in [rawItemIds] again ([HeldShoppingWrite.rawItemIds]).
  Future<void> restoreItems(
    List<ShoppingItem> items, {
    Set<String> rawItemIds = const {},
  });

  /// Applies the groups [edit] changes against [original], the item the editor
  /// started from, onto the item as stored when the write runs, each only when
  /// it then differs from the stored one: a group changed elsewhere meanwhile
  /// stays unless the user changed it too. Quantity and unit travel together as
  /// the editor shows them. An unknown unit key passes only when the edit
  /// leaves the unit as it started. Does nothing for an item that does not
  /// exist locally.
  Future<void> updateItem(ShoppingItem original, ShoppingItemEdit edit);

  /// With [hold], the sync core holds the command back for that long
  /// ([SyncCore.write]); the result can then be passed to [withdraw].
  Future<HeldShoppingWrite> setChecked(
    String itemId, {
    required bool checked,
    Duration? hold,
  });

  /// Queues one delete for every id the device knows and skips the others.
  /// [hold] works as in [setChecked], except for raw items that may still be
  /// open on the server: their deletion is sent at once and cannot be withdrawn.
  Future<HeldShoppingWrite> deleteItems(
    Iterable<String> itemIds, {
    Duration? hold,
  });

  /// Like [deleteItems], but only for items that are still checked when the
  /// write runs; the other ids are skipped.
  Future<HeldShoppingWrite> deleteCheckedItems(
    Iterable<String> itemIds, {
    Duration? hold,
  });

  /// Takes back a held check or deletion before the server has seen it
  /// ([SyncCore.withdraw]) and puts the items back as they were, deleted ones
  /// with their id and recipe link, but with newer values the server sent
  /// meanwhile. Returns `false` without any change once that is no longer
  /// possible, also after the server changed a checked item or deleted any of
  /// the items. Throws [ShoppingListUnavailableException] for an item whose
  /// list is gone.
  Future<bool> withdraw(HeldShoppingWrite held);

  /// Keeps every held write back for at least [hold] from now
  /// ([SyncCore.extendHold]).
  void extendHold(Duration hold);
}
