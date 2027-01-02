import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/time/clock_provider.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../credits/models/restriction/restricted_action.dart';
import '../../../credits/widgets/restriction/show_account_restriction.dart';
import '../../models/categories/market_category.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';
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
import 'last_change_label.dart';
import 'shopping_item_sheet_guard.dart';
import 'shopping_list_overlays.dart';

Future<void> openShoppingItemMenu(
  BuildContext context,
  WidgetRef ref,
  String listId,
  ShoppingItem item, {
  required ShoppingListMember? lastChangedBy,
  required bool isWaitingToSync,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final shownLastChange = lastChangedBy == null
      ? null
      : lastChangeLabel(
          translations,
          person: lastChangedBy,
          changedAt: item.changedAt,
          now: ref.read(appClockProvider).now(),
        );
  final followUp = await _showItemSheet<AsyncCallback>(
    context,
    listId: listId,
    itemId: item.id,
    builder: (close) => ShoppingItemMenuView(
      item: item,
      lastChangeLabel: shownLastChange,
      isWaitingToSync: isWaitingToSync,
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
      onDelete: () => close(
        _deleteFollowUp(context, ref, listId, item, messenger, translations),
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
  if (!ensureAccountMay(ref, RestrictedAction.write)) {
    return;
  }
  final current = _storedItemOf(ref, listId, tappedItem);
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  final report = shoppingWriteReporter(context);
  final update = _itemUpdaterOf(ref);
  final categoryOrder = _categoryOrderOf(ref);
  final followUp = await _showItemSheet<AsyncCallback>(
    context,
    listId: listId,
    itemId: current.id,
    builder: (close) => ShoppingItemEditorView(
      item: current,
      categoryOrder: categoryOrder,
      onSave: (edit) => close(() async => report(await update(current, edit))),
      onDelete: () => close(
        _deleteFollowUp(context, ref, listId, current, messenger, translations),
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
  if (!ensureAccountMay(ref, RestrictedAction.write)) {
    return;
  }
  final current = _storedItemOf(ref, listId, tappedItem);
  final report = shoppingWriteReporter(context);
  final update = _itemUpdaterOf(ref);
  final categoryOrder = _categoryOrderOf(ref);
  final category = await _showItemSheet<MarketCategory>(
    context,
    listId: listId,
    itemId: current.id,
    builder: (close) => ShoppingCategoryChoiceView(
      order: categoryOrder,
      selected: current.category,
      onSelected: close,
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
  report(await update(current, edit));
}

Future<T?> _showItemSheet<T>(
  BuildContext context, {
  required String listId,
  required String itemId,
  required Widget Function(ValueChanged<T?> close) builder,
}) => showAppBottomSheet<T>(
  context,
  routeSettings: shoppingListOverlaySettings,
  builder: (_, close) => ShoppingItemSheetGuard(
    listId: listId,
    itemId: itemId,
    onGone: () => close(null),
    child: builder(close),
  ),
);

AsyncCallback _deleteFollowUp(
  BuildContext context,
  WidgetRef ref,
  String listId,
  ShoppingItem item,
  ScaffoldMessengerState messenger,
  Translations translations,
) => () async {
  if (context.mounted) {
    await deleteShoppingItemWithUndo(
      ref,
      messenger,
      translations,
      _storedItemOf(ref, listId, item),
    );
  }
};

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
