import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../models/screen/cleanup_scope.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../providers/screen/shopping_list_screen_state_provider.dart';
import '../../views/menus/shopping_list_menu_view.dart';
import '../../views/menus/shopping_list_stub_menu_view.dart';
import '../dialogs/shopping_list_dialogs.dart';
import 'shopping_list_overlays.dart';

Future<void> openShoppingListMenu(BuildContext context, WidgetRef ref) async {
  final state = ref.read(shoppingListScreenStateProvider);
  final followUp = await switch (state) {
    final ShoppingListScreenOpened opened => _showListMenu(
      context,
      ref,
      opened,
    ),
    _ => _showStubMenu(context),
  };
  if (followUp != null && context.mounted) {
    await followUp();
  }
}

Future<AsyncCallback?> _showListMenu(
  BuildContext context,
  WidgetRef ref,
  ShoppingListScreenOpened state,
) => showAppBottomSheet<AsyncCallback>(
  context,
  routeSettings: shoppingListOverlaySettings,
  builder: (_, close) => ShoppingListMenuView(
    listName: state.name,
    checkedItemCount: state.checkedItemCount,
    totalItemCount: state.totalItemCount,
    onRemoveChecked: () => close(
      () => confirmShoppingListCleanup(
        context,
        ref,
        state,
        CleanupScope.checkedOnly,
      ),
    ),
    onClearList: () => close(
      () => confirmShoppingListCleanup(context, ref, state, CleanupScope.all),
    ),
    onSortCategories: () => close(() async {
      unawaited(context.router.push(const ShoppingCategoryOrderRoute()));
    }),
    onRename: () => close(
      () => openRenameShoppingListDialog(
        context,
        ref,
        listId: state.listId,
        currentName: state.name,
        routeSettings: shoppingListOverlaySettings,
      ),
    ),
    onDeleteList: state.isOwned
        ? () => close(() => confirmDeleteShoppingList(context, ref, state))
        : null,
    onOpenSettings: () => close(() => _openSettings(context)),
  ),
);

Future<AsyncCallback?> _showStubMenu(BuildContext context) =>
    showAppBottomSheet<AsyncCallback>(
      context,
      builder: (_, close) => ShoppingListStubMenuView(
        onOpenSettings: () => close(() => _openSettings(context)),
      ),
    );

Future<void> _openSettings(BuildContext context) async {
  unawaited(context.router.push(const SettingsRoute()));
}
