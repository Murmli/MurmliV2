import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../core/widgets/confirmation_dialog.dart';
import 'models/shopping_list_summary.dart';
import 'providers/opened_shopping_list_provider.dart';
import 'providers/shopping_list_overview_provider.dart';
import 'providers/shopping_list_repository.dart';
import 'shopping_list_name.dart';
import 'shopping_list_write.dart';
import 'widgets/shopping_list_name_dialog.dart';

Future<void> createAndOpenShoppingList(
  BuildContext context,
  WidgetRef ref,
) async {
  final dialog = context.t.shoppingList.lists.createDialog;
  final name = await showShoppingListNameDialog(
    context,
    title: dialog.title,
    confirmLabel: dialog.confirm,
    cancelLabel: dialog.cancel,
    hint: dialog.hint,
  );
  if (name == null || !context.mounted) {
    return;
  }
  late final String listId;
  final created = await runShoppingListWrite(
    context,
    () async => listId = await ref
        .read(shoppingListRepositoryProvider)
        .createList(name),
  );
  if (created && context.mounted) {
    await ref.read(lastOpenedShoppingListIdProvider.notifier).open(listId);
  }
}

Future<void> renameOpenedShoppingList(
  BuildContext context,
  WidgetRef ref,
) async {
  final list = ref.read(currentShoppingListProvider).value;
  if (list == null) {
    return;
  }
  final dialog = context.t.shoppingList.lists.renameDialog;
  final name = await showShoppingListNameDialog(
    context,
    title: dialog.title,
    confirmLabel: dialog.confirm,
    cancelLabel: dialog.cancel,
    initialName: list.name,
  );
  if (name == null || !context.mounted) {
    return;
  }
  await runShoppingListWrite(
    context,
    () => ref.read(shoppingListRepositoryProvider).renameList(list.id, name),
  );
}

/// Opens the next list by name before deleting, so the disappearing list is
/// not taken for one deleted elsewhere.
Future<void> confirmAndDeleteOpenedShoppingList(
  BuildContext context,
  WidgetRef ref,
) async {
  final list = ref.read(currentShoppingListProvider).value;
  if (list == null) {
    return;
  }
  final translations = context.t;
  final dialog = translations.shoppingList.menu.deleteListDialog;
  final confirmed = await showConfirmationDialog(
    context,
    icon: Icons.delete_outline,
    isDestructive: true,
    title: dialog.title(name: shoppingListDisplayName(list.name, translations)),
    message: dialog.message(n: list.items.length),
    cancelLabel: dialog.cancel,
    confirmLabel: dialog.confirm,
  );
  if (!confirmed || !context.mounted) {
    return;
  }
  final nextListId = _nextListId(
    ref.read(shoppingListsProvider).value ?? const [],
    list.id,
  );
  if (nextListId != null) {
    await ref.read(lastOpenedShoppingListIdProvider.notifier).open(nextListId);
  }
  if (context.mounted) {
    await runShoppingListWrite(
      context,
      () => ref.read(shoppingListRepositoryProvider).deleteList(list.id),
    );
  }
}

/// The list after [listId] by name, after the last one the one before it.
String? _nextListId(List<ShoppingListSummary> lists, String listId) {
  final index = lists.indexWhere((list) => list.id == listId);
  final remainingLists = [...lists]..removeWhere((list) => list.id == listId);
  if (remainingLists.isEmpty) {
    return null;
  }
  return remainingLists[index.clamp(0, remainingLists.length - 1)].id;
}
