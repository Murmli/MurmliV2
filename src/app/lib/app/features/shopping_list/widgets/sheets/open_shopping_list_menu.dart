import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/router/app_router.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../credits/models/restriction/restricted_action.dart';
import '../../../credits/widgets/restriction/show_account_restriction.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../providers/items/shopping_sample_items_provider.dart';
import '../../providers/screen/shopping_debug_tools_provider.dart';
import '../../providers/screen/shopping_list_screen_state_provider.dart';
import '../../views/menus/shopping_debug_menu_section.dart';
import '../../views/menus/shopping_list_menu_view.dart';
import '../../views/menus/shopping_list_stub_menu_view.dart';
import '../dialogs/shopping_list_dialogs.dart';
import '../feedback/show_deletion_undo.dart';
import '../feedback/show_shopping_write_result.dart';
import '../sharing/invite/invite_sheet.dart';
import '../sharing/members/members_sheet.dart';
import 'current_list_follow_up.dart';
import 'shopping_list_overlays.dart';

Future<void> openShoppingListMenu(BuildContext context, WidgetRef ref) async {
  final state = ref.read(shoppingListScreenStateProvider);
  final sampleItems = ref.read(shoppingDebugToolsProvider)
      ? ref.read(shoppingSampleItemsProvider)
      : null;
  await runSheetFollowUp(context, switch (state) {
    final ShoppingListScreenOpened opened => _showListMenu(
      context,
      ref,
      opened,
      sampleItems,
    ),
    _ => _showStubMenu(context, hasDebugSection: sampleItems != null),
  });
}

Future<AsyncCallback?> _showListMenu(
  BuildContext context,
  WidgetRef ref,
  ShoppingListScreenOpened state,
  ShoppingSampleItems? sampleItems,
) => showAppBottomSheet<AsyncCallback>(
  context,
  routeSettings: shoppingListOverlaySettings,
  builder: (_, close) => ShoppingListMenuView(
    listName: state.name,
    checkedItemCount: state.checkedItemCount,
    totalItemCount: state.totalItemCount,
    onRemoveChecked: () => close(
      onCurrentList(
        ref,
        state.listId,
        (list) => removeCheckedItemsWithUndo(
          ref,
          ScaffoldMessenger.of(context),
          context.t,
          list,
        ),
      ),
    ),
    onClearList: () => close(
      onCurrentList(
        ref,
        state.listId,
        (list) => confirmShoppingListCleanup(context, ref, list),
      ),
    ),
    onSortCategories: () =>
        close(() => context.router.push(const ShoppingCategoryOrderRoute())),
    onRename: () => close(
      onCurrentList(
        ref,
        state.listId,
        (list) => openRenameShoppingListDialog(
          context,
          ref,
          listId: list.listId,
          currentName: list.name,
          routeSettings: shoppingListOverlaySettings,
        ),
      ),
    ),
    onShareList: _canBeShared(state)
        ? () => close(
            onCurrentList(ref, state.listId, (list) async {
              if (_canBeShared(list)) {
                await openInviteSheet(context, listId: list.listId);
              }
            }),
          )
        : null,
    onOpenMembers: state.isShared
        ? () => close(
            onCurrentList(
              ref,
              state.listId,
              (list) => openMembersSheet(context, ref, listId: list.listId),
            ),
          )
        : null,
    onDeleteList: state.isOwned
        ? () => close(deleteOwnCurrentList(context, ref, state.listId))
        : null,
    onOpenSettings: () => close(() => _openSettings(context)),
    debugSection: sampleItems == null
        ? null
        : ShoppingDebugMenuSection(
            onAddSampleItems: () => close(
              () => _writeSampleItems(
                context,
                ref,
                state.listId,
                sampleItems.addSamples,
              ),
            ),
            onFillList: () => close(
              () => _writeSampleItems(
                context,
                ref,
                state.listId,
                sampleItems.fill,
              ),
            ),
          ),
  ),
);

bool _canBeShared(ShoppingListScreenOpened list) =>
    list.isOwned && !list.isShared;

Future<AsyncCallback?> _showStubMenu(
  BuildContext context, {
  required bool hasDebugSection,
}) => showAppBottomSheet<AsyncCallback>(
  context,
  builder: (_, close) => ShoppingListStubMenuView(
    onOpenSettings: () => close(() => _openSettings(context)),
    debugSection: hasDebugSection ? const ShoppingDebugMenuSection() : null,
  ),
);

Future<void> _writeSampleItems(
  BuildContext context,
  WidgetRef ref,
  String listId,
  Future<ShoppingWriteResult> Function(String listId, Translations translations)
  write,
) async {
  if (!ensureAccountMay(ref, RestrictedAction.write)) {
    return;
  }
  final report = shoppingWriteReporter(context);
  final translations = context.t;
  report(await write(listId, translations));
}

Future<void> _openSettings(BuildContext context) =>
    context.router.push(const SettingsRoute());
