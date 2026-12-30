import '../../../../core/sync/data_types/sync_command_kind.dart';
import '../../../../core/sync/sync_write_transaction.dart';
import '../../models/items/shopping_item.dart';
import '../../models/writing/held_shopping_write.dart';
import '../../sync/shopping_list_item_data_type.dart';
import '../../sync/shopping_list_item_fields.dart';

const _itemType = ShoppingListItemDataType();

const _contentFields = {
  shoppingListItemNameField,
  shoppingListItemQuantityField,
  shoppingListItemUnitField,
  shoppingListItemCategoryField,
};

/// Queues one delete for each of [items]. An open item the AI of the server
/// may refine is never held back: until the server knows of the deletion, it
/// could still turn the item into several.
Future<HeldShoppingWrite> deleteStoredItems(
  SyncWriteTransaction transaction,
  List<ShoppingItem> items,
) async {
  final commandIds = <String>[];
  final rawItemIds = <String>{};
  for (final item in items) {
    final queuedCommands = await transaction.queuedCommandsOf(
      dataType: _itemType,
      recordId: item.id,
    );
    final isRawOnServer = _isRawOnServer(item, queuedCommands);
    if (isRawOnServer && !queuedCommands.any(_changesContent)) {
      rawItemIds.add(item.id);
    }
    commandIds.add(
      await transaction.delete(
        dataType: _itemType,
        scopeId: item.listId,
        recordId: item.id,
        exemptFromHold: isRawOnServer && !item.checked,
      ),
    );
  }
  return HeldShoppingWrite(
    commandIds: commandIds,
    itemsBefore: items,
    rawItemIds: rawItemIds,
  );
}

/// Also when a change of the content waits, which the server does not know
/// yet.
bool _isRawOnServer(
  ShoppingItem item,
  List<SyncQueuedCommand> queuedCommands,
) =>
    item.aiPending ||
    queuedCommands.any(
      (command) =>
          command.kind == SyncCommandKind.create &&
          command.fields?[shoppingListItemFreeTextField] == true,
    );

bool _changesContent(SyncQueuedCommand command) =>
    command.kind == SyncCommandKind.setFields &&
    (command.fields?.keys.any(_contentFields.contains) ?? false);
