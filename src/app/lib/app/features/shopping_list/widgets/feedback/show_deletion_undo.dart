import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/accessibility/accessibility_action_timeout_provider.dart';
import '../../../../ui_kit/components/notices/countdown_bar.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/items/shopping_item.dart';
import '../../models/screen/cleanup_preview.dart';
import '../../models/screen/cleanup_scope.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/writing/held_shopping_write.dart';
import '../../models/writing/shopping_write_holds.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../providers/items/deletion_undo_queue_provider.dart';
import '../../providers/items/longer_deletion_undo_provider.dart';
import '../../providers/items/shopping_item_actions_provider.dart';
import '../../providers/lists/opened_shopping_list_provider.dart';
import 'show_shopping_write_result.dart';

/// Deletes [item] and offers to undo it together with every deletion still in
/// the queue. A failed deletion only reports its result.
Future<ShoppingWriteResult> deleteShoppingItemWithUndo(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  Translations translations,
  ShoppingItem item,
) {
  final deletion = translations.shoppingList.deletion;
  return _deleteWithUndo(
    ref,
    messenger,
    translations,
    delete: (actions, hold) => actions.delete([item.id], hold: hold),
    message: (queuedItems) => queuedItems.length == 1
        ? deletion.single(name: queuedItems.single.name)
        : deletion.multiple(count: queuedItems.length),
  );
}

/// Removes the checked items of [list] and offers to undo it like
/// [deleteShoppingItemWithUndo]; restored items come back checked. Does
/// nothing without checked items.
Future<void> removeCheckedItemsWithUndo(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  Translations translations,
  ShoppingListScreenOpened list,
) async {
  final items = cleanupItemsOf(list, CleanupScope.checkedOnly);
  if (items.isEmpty) {
    return;
  }
  await _deleteWithUndo(
    ref,
    messenger,
    translations,
    delete: (actions, hold) =>
        actions.deleteChecked([for (final item in items) item.id], hold: hold),
    message: (queuedItems) => queuedItems.length == 1
        ? translations.shoppingList.deletion.removedSingle(
            name: queuedItems.single.name,
          )
        : translations.shoppingList.deletion.removed(n: queuedItems.length),
  );
}

Future<ShoppingWriteResult> _deleteWithUndo(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  Translations translations, {
  required Future<ShoppingWriteResult> Function(
    ShoppingItemActions actions,
    Duration hold,
  )
  delete,
  required String Function(List<ShoppingItem> queuedItems) message,
}) async {
  final actions = ref.read(shoppingItemActionsProvider);
  final queue = ref.read(deletionUndoQueueProvider.notifier);
  final duration = _undoDuration(
    base: ref.read(longerDeletionUndoProvider)
        ? longerDeletionUndoDuration
        : deletionUndoDuration,
    actionTimeout: ref.read(accessibilityActionTimeoutProvider),
    assistiveTechnology: MediaQuery.accessibleNavigationOf(messenger.context),
  );
  final result = await delete(actions, deletionCommandHold(duration));
  if (result is! ShoppingWritten) {
    showShoppingWriteResult(messenger, translations, result);
    return result;
  }
  final deletion = result.held ?? const HeldShoppingWrite();
  if (deletion.itemsBefore.isEmpty) {
    return result;
  }
  final queued = queue.add(deletion);
  // Hiding only the current message would queue this one behind an earlier
  // one still waiting for the current message to leave.
  messenger.clearSnackBars();
  final controller = messenger.showSnackBar(
    SnackBar(
      duration: duration,
      persist: false,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.space8,
        children: [
          Text(
            message(queued.itemsBefore),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          CountdownBar(duration: duration, delay: deletionUndoEntrance),
        ],
      ),
      action: SnackBarAction(
        label: translations.shoppingList.deletion.undo,
        onPressed: () => unawaited(
          _restore(actions, queue.takeAll(), messenger, translations),
        ),
      ),
    ),
    snackBarAnimationStyle: const AnimationStyle(
      duration: deletionUndoEntrance,
    ),
  );
  final listChange = ref.context.mounted
      ? ref.listenManual(
          openedShoppingListProvider.select((state) => state.listId),
          (_, _) => messenger.hideCurrentSnackBar(),
        )
      : null;
  unawaited(
    controller.closed.then((reason) {
      listChange?.close();
      if (reason != SnackBarClosedReason.action) {
        queue.clearIfLatest(queued);
      }
    }),
  );
  return result;
}

Duration _undoDuration({
  required Duration base,
  required Duration? actionTimeout,
  required bool assistiveTechnology,
}) {
  final minimum =
      actionTimeout ??
      (assistiveTechnology ? longerDeletionUndoDuration : Duration.zero);
  return minimum > base ? minimum : base;
}

Future<void> _restore(
  ShoppingItemActions actions,
  HeldShoppingWrite undo,
  ScaffoldMessengerState messenger,
  Translations translations,
) async {
  if (undo.itemsBefore.isEmpty) {
    return;
  }
  showShoppingWriteResult(
    messenger,
    translations,
    await actions.restore(undo.itemsBefore, heldDeletion: undo),
  );
}
