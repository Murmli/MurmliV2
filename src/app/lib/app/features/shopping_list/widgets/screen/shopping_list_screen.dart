import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/network/network_available_provider.dart';
import '../../../../ui_kit/foundations/app_haptics.dart';
import '../../models/items/shopping_item.dart';
import '../../models/screen/cleanup_scope.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../providers/items/shopping_item_actions_provider.dart';
import '../../providers/items/shopping_item_entry_provider.dart';
import '../../providers/screen/checked_section_expanded_provider.dart';
import '../../providers/screen/shopping_list_screen_state_provider.dart';
import '../../views/screen/shopping_list_screen_view.dart';
import '../dialogs/shopping_list_dialogs.dart';
import '../feedback/show_shopping_write_result.dart';
import '../sheets/open_shopping_list_switcher.dart';
import '../sheets/shopping_item_sheets.dart';
import 'shopping_list_header.dart';
import 'vanished_list_switcher.dart';

class ShoppingListScreen extends HookConsumerWidget {
  const ShoppingListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useVanishedListSwitcher(
      context,
      ref,
      openSwitcher: () => openShoppingListSwitcher(context, ref),
    );
    final state = ref.watch(shoppingListScreenStateProvider);
    final messenger = ScaffoldMessenger.of(context);
    final translations = context.t;
    final actions = ref.watch(shoppingItemActionsProvider);

    Future<ShoppingWriteResult> deleteItem(ShoppingItem item) async {
      final result = await actions.delete([item.id]);
      showShoppingWriteResult(messenger, translations, result);
      return result;
    }

    return ShoppingListScreenView(
      state: state,
      header: const ShoppingListHeader(),
      pendingEntries: ref.watch(shoppingItemEntryProvider),
      isOffline: !ref.watch(networkAvailableProvider),
      onCreateList: () => unawaited(openCreateShoppingListDialog(context, ref)),
      onSubmitEntry: (text) {
        if (state case ShoppingListScreenOpened(:final listId)) {
          unawaited(_submitEntry(ref, messenger, translations, listId, text));
        }
      },
      onToggleChecked: (item) => unawaited(
        actions
            .setChecked(item.id, checked: !item.checked)
            .then(
              (result) =>
                  showShoppingWriteResult(messenger, translations, result),
            ),
      ),
      onOpenMenu: (item) {
        if (state case ShoppingListScreenOpened(:final listId)) {
          unawaited(openShoppingItemMenu(context, ref, listId, item));
        }
      },
      onEdit: (item) {
        if (state case ShoppingListScreenOpened(:final listId)) {
          unawaited(openShoppingItemEditor(context, ref, listId, item));
        }
      },
      onDelete: (item) async => await deleteItem(item) is ShoppingWritten,
      onToggleCheckedSection: () =>
          unawaited(ref.read(checkedSectionExpandedProvider.notifier).toggle()),
      onClearChecked: () {
        if (state case final ShoppingListScreenOpened opened) {
          unawaited(
            confirmShoppingListCleanup(
              context,
              ref,
              opened,
              CleanupScope.checkedOnly,
            ),
          );
        }
      },
    );
  }

  Future<void> _submitEntry(
    WidgetRef ref,
    ScaffoldMessengerState messenger,
    Translations translations,
    String listId,
    String text,
  ) async {
    final result = await ref
        .read(shoppingItemEntryProvider.notifier)
        .submit(listId: listId, text: text);
    if (result is ShoppingWritten) {
      unawaited(AppHaptics.confirmation());
    }
    if (result != null) {
      showShoppingWriteResult(messenger, translations, result);
    }
  }
}
