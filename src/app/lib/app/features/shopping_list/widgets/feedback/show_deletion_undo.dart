import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../models/items/shopping_item.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../providers/items/deletion_undo_queue_provider.dart';
import '../../providers/items/shopping_item_actions_provider.dart';
import 'show_shopping_write_result.dart';

const _undoDuration = Duration(seconds: 4);

/// Deletes [item] and offers to undo it together with every deletion still in
/// the queue. A failed deletion only reports its result.
Future<ShoppingWriteResult> deleteShoppingItemWithUndo(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  Translations translations,
  ShoppingItem item,
) async {
  final actions = ref.read(shoppingItemActionsProvider);
  final queue = ref.read(deletionUndoQueueProvider.notifier);
  final result = await actions.delete([item.id]);
  if (result is! ShoppingWritten) {
    showShoppingWriteResult(messenger, translations, result);
    return result;
  }
  final queuedItems = queue.add(item);
  final deletion = translations.shoppingList.deletion;
  messenger.hideCurrentSnackBar();
  final controller = messenger.showSnackBar(
    SnackBar(
      duration: _undoDuration,
      persist: false,
      content: Text(
        queuedItems.length == 1
            ? deletion.single(name: item.name)
            : deletion.multiple(count: queuedItems.length),
      ),
      action: SnackBarAction(
        label: deletion.undo,
        onPressed: () => unawaited(
          _restore(actions, queue.takeAll(), messenger, translations),
        ),
      ),
    ),
  );
  unawaited(
    controller.closed.then((reason) {
      if (reason != SnackBarClosedReason.action) {
        queue.clearIfLatest(queuedItems);
      }
    }),
  );
  return result;
}

Future<void> _restore(
  ShoppingItemActions actions,
  List<ShoppingItem> items,
  ScaffoldMessengerState messenger,
  Translations translations,
) async {
  if (items.isEmpty) {
    return;
  }
  showShoppingWriteResult(
    messenger,
    translations,
    await actions.restore(items),
  );
}
