import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../models/screen/cleanup_preview.dart';
import '../../models/screen/cleanup_scope.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../providers/items/shopping_item_actions_provider.dart';
import '../../providers/lists/opened_shopping_list_provider.dart';
import '../../providers/lists/shopping_list_actions_provider.dart';
import '../../views/lists/shopping_list_name_dialog.dart';
import '../../views/menus/cleanup_confirmation.dart';
import '../feedback/show_shopping_write_result.dart';
import '../sheets/shopping_list_overlays.dart';

Future<void> openCreateShoppingListDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final openedList = ref.read(openedShoppingListProvider.notifier);
  final name = await showShoppingListNameDialog(
    context,
    kind: ShoppingListNameDialogKind.create,
  );
  if (name == null) {
    return;
  }
  showShoppingWriteResult(
    messenger,
    translations,
    await openedList.createList(name),
  );
}

Future<void> confirmShoppingListCleanup(
  BuildContext context,
  WidgetRef ref,
  ShoppingListScreenOpened state,
  CleanupScope scope,
) async {
  final preview = buildCleanupPreview(state, scope);
  if (preview == null) {
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final actions = ref.read(shoppingItemActionsProvider);
  if (!await showCleanupConfirmation(
    context,
    preview,
    routeSettings: shoppingListOverlaySettings,
  )) {
    return;
  }
  showShoppingWriteResult(
    messenger,
    translations,
    await actions.confirmCleanup(preview),
  );
}

Future<void> openRenameShoppingListDialog(
  BuildContext context,
  WidgetRef ref, {
  required String listId,
  required String currentName,
  RouteSettings? routeSettings,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final actions = ref.read(shoppingListActionsProvider);
  final name = await showShoppingListNameDialog(
    context,
    kind: ShoppingListNameDialogKind.rename,
    initialName: currentName,
    routeSettings: routeSettings,
  );
  if (name == null) {
    return;
  }
  showShoppingWriteResult(
    messenger,
    translations,
    await actions.rename(listId, name),
  );
}

Future<void> confirmDeleteShoppingList(
  BuildContext context,
  WidgetRef ref,
  ShoppingListScreenOpened state,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final openedList = ref.read(openedShoppingListProvider.notifier);
  if (!await showDeleteListConfirmation(
    context,
    listName: state.name,
    itemCount: state.totalItemCount,
    routeSettings: shoppingListOverlaySettings,
  )) {
    return;
  }
  showShoppingWriteResult(
    messenger,
    translations,
    await openedList.deleteList(state.listId),
  );
}
