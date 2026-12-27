import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/time/clock_provider.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../models/categories/market_category.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';
import '../../models/items/shopping_item_last_change.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../providers/categories/shopping_category_order_provider.dart';
import '../../providers/items/shopping_item_actions_provider.dart';
import '../../providers/items/shopping_items_provider.dart';
import '../../providers/screen/collapsed_shopping_categories_provider.dart';
import '../../views/editor/shopping_category_choice_view.dart';
import '../../views/editor/shopping_item_editor_view.dart';
import '../../views/menus/shopping_item_menu_view.dart';
import '../feedback/show_deletion_undo.dart';
import '../feedback/show_shopping_write_result.dart';
import 'shopping_item_sheet_guard.dart';
import 'shopping_list_overlays.dart';

Future<void> openShoppingItemMenu(
  BuildContext context,
  WidgetRef ref,
  String listId,
  ShoppingItem item, {
  required ShoppingListMember? lastChangedBy,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final lastChange = lastChangedBy == null
      ? null
      : ShoppingItemLastChange.of(
          person: lastChangedBy,
          changedAt: item.changedAt,
          now: ref.read(appClockProvider).now(),
        );
  final followUp = await showAppBottomSheet<AsyncCallback>(
    context,
    routeSettings: shoppingListOverlaySettings,
    builder: (_, close) => ShoppingItemSheetGuard(
      listId: listId,
      itemId: item.id,
      onGone: () => close(null),
      child: ShoppingItemMenuView(
        item: item,
        lastChange: lastChange,
        onEdit: () => close(() async {
          if (context.mounted) {
            await openShoppingItemEditor(context, ref, listId, item);
          }
        }),
        onChangeCategory: () => close(() async {
          if (context.mounted) {
            await _openCategoryChoice(context, ref, listId, item);
          }
        }),
        onDelete: () => close(() async {
          if (context.mounted) {
            await deleteShoppingItemWithUndo(
              ref,
              messenger,
              translations,
              _storedItemOf(ref, listId, item),
            );
          }
        }),
      ),
    ),
  );
  await followUp?.call();
}

ShoppingItem _storedItemOf(WidgetRef ref, String listId, ShoppingItem item) {
  final items = ref.read(shoppingItemsProvider(listId)).value ?? const [];
  return items.firstWhere(
    (candidate) => candidate.id == item.id,
    orElse: () => item,
  );
}

Future<void> openShoppingItemEditor(
  BuildContext context,
  WidgetRef ref,
  String listId,
  ShoppingItem tappedItem,
) async {
  final current = _storedItemOf(ref, listId, tappedItem);
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final update = _itemUpdaterOf(ref);
  final categoryOrder = _categoryOrderOf(ref);
  final followUp = await showAppBottomSheet<AsyncCallback>(
    context,
    routeSettings: shoppingListOverlaySettings,
    builder: (_, close) => ShoppingItemSheetGuard(
      listId: listId,
      itemId: current.id,
      onGone: () => close(null),
      child: ShoppingItemEditorView(
        item: current,
        categoryOrder: categoryOrder,
        onSave: (edit) => close(
          () async => showShoppingWriteResult(
            messenger,
            translations,
            await update(current, edit),
          ),
        ),
        onDelete: () => close(() async {
          if (context.mounted) {
            await deleteShoppingItemWithUndo(
              ref,
              messenger,
              translations,
              _storedItemOf(ref, listId, current),
            );
          }
        }),
      ),
    ),
  );
  await followUp?.call();
}

Future<void> _openCategoryChoice(
  BuildContext context,
  WidgetRef ref,
  String listId,
  ShoppingItem tappedItem,
) async {
  final current = _storedItemOf(ref, listId, tappedItem);
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final update = _itemUpdaterOf(ref);
  final categoryOrder = _categoryOrderOf(ref);
  final category = await showAppBottomSheet<MarketCategory>(
    context,
    routeSettings: shoppingListOverlaySettings,
    builder: (_, close) => ShoppingItemSheetGuard(
      listId: listId,
      itemId: current.id,
      onGone: () => close(null),
      child: ShoppingCategoryChoiceView(
        order: categoryOrder,
        selected: current.category,
        onSelected: close,
      ),
    ),
  );
  if (category == null) {
    return;
  }
  final edit = ShoppingItemEdit(
    name: current.name,
    quantity: current.quantity,
    unitKey: current.unitKey,
    category: category,
  );
  showShoppingWriteResult(messenger, translations, await update(current, edit));
}

List<MarketCategory> _categoryOrderOf(WidgetRef ref) =>
    ref.read(shoppingCategoryOrderProvider).value ?? MarketCategory.values;

Future<ShoppingWriteResult> Function(
  ShoppingItem current,
  ShoppingItemEdit edit,
)
_itemUpdaterOf(WidgetRef ref) {
  final actions = ref.read(shoppingItemActionsProvider);
  final collapsedCategories = ref.read(
    collapsedShoppingCategoriesProvider.notifier,
  );
  return (current, edit) async {
    final result = await actions.update(current, edit);
    if (result is ShoppingWritten && edit.category != current.category) {
      await collapsedCategories.expand([edit.category]);
    }
    return result;
  };
}
