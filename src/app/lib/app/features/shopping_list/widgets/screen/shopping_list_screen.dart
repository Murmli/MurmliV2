import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/account_status/account_rights_provider.dart';
import '../../../../core/network/network_available_provider.dart';
import '../../../../core/sync/sync_scheduler.dart';
import '../../../../ui_kit/foundations/app_haptics.dart';
import '../../../../ui_kit/hooks/use_restartable_delay.dart';
import '../../../credits/models/restriction/restricted_action.dart';
import '../../../credits/providers/credits_provider.dart';
import '../../../credits/widgets/restriction/show_account_restriction.dart';
import '../../models/items/shopping_item.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../../models/sync_status/sync_status.dart';
import '../../models/writing/shopping_write_holds.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../providers/items/held_checked_items_provider.dart';
import '../../providers/items/shopping_item_actions_provider.dart';
import '../../providers/items/shopping_item_entry_provider.dart';
import '../../providers/screen/checked_section_expanded_provider.dart';
import '../../providers/screen/collapsed_shopping_categories_provider.dart';
import '../../providers/screen/shopping_entry_example_counter_provider.dart';
import '../../providers/screen/shopping_list_screen_state_provider.dart';
import '../../providers/sharing/members/shopping_list_people_provider.dart';
import '../../providers/sync_status/sync_status_provider.dart';
import '../../providers/sync_status/waiting_shopping_item_ids_provider.dart';
import '../../views/screen/shopping_list_screen_view.dart';
import '../dialogs/shopping_list_dialogs.dart';
import '../feedback/show_deletion_undo.dart';
import '../feedback/show_shopping_write_result.dart';
import '../sheets/open_shopping_list_switcher.dart';
import '../sheets/shopping_item_sheets.dart';
import '../sync_status/shopping_list_status_line.dart';
import '../sync_status/use_settled_sync_status.dart';
import 'shopping_list_header.dart';
import 'shopping_list_scroll_controller.dart';
import 'shopping_list_tab_visibility.dart';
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
    final credits = ref.watch(currentCreditsProvider.notifier);
    final isTabSelected = isShoppingListTabSelected(context);
    useEffect(() {
      if (isTabSelected) {
        unawaited(credits.refresh());
      }
      return null;
    }, [isTabSelected]);
    final state = ref.watch(shoppingListScreenStateProvider);
    final people = switch (state) {
      ShoppingListScreenOpened(:final listId, isShared: true) =>
        ref.watch(shoppingListPeopleProvider(listId)).value ?? const {},
      _ => const <String, ShoppingListMember>{},
    };
    final waitingItemIds = switch (state) {
      ShoppingListScreenOpened(:final listId) => ref.watch(
        waitingShoppingItemIdsProvider(listId),
      ),
      _ => const <String>{},
    };
    final mayWrite = ref.watch(
      accountRightsProvider.select((rights) => rights.mayWrite),
    );
    final messenger = ScaffoldMessenger.of(context);
    final translations = context.t;
    final actions = ref.watch(shoppingItemActionsProvider);
    final heldItems = ref.read(heldCheckedItemsProvider.notifier);
    final examples = translations.shoppingList.entry.examples;
    final exampleCounter = ref.watch(shoppingEntryExampleCounterProvider);
    final restartHold = useRestartableDelay(
      checkedItemHoldDuration,
      heldItems.releaseAll,
    );
    final togglingItemIds = useMemoized(() => <String>{});
    // Not in the status line, which is gone while the items of another list
    // load.
    final shownSyncStatus = useSettledSyncStatus(
      ref.watch(currentSyncStatusProvider),
    );
    // The markers appear together with the status in the line, never before it.
    final markedItemIds = shownSyncStatus == SyncStatus.synced
        ? const <String>{}
        : waitingItemIds;

    Future<ShoppingWriteResult> uncheck(ShoppingItem item) async {
      final held = ref.read(heldCheckedItemsProvider);
      if (held.containsKey(item.id) && held.length > 1) {
        restartHold();
      }
      final result = await actions.uncheck(item.id, heldCheck: held[item.id]);
      if (context.mounted) {
        heldItems.release(item.id);
      }
      return result;
    }

    Future<ShoppingWriteResult> check(ShoppingItem item) async {
      heldItems.hold(item.id);
      restartHold();
      final result = await actions.checkHeld(item.id);
      if (!context.mounted) {
        return result;
      }
      if (result is! ShoppingWritten) {
        heldItems.release(item.id);
      } else if (result.held case final held?) {
        heldItems.attachCheck(item.id, held);
      }
      return result;
    }

    Future<void> toggleChecked(ShoppingItem item) async {
      if (!togglingItemIds.add(item.id)) {
        return;
      }
      try {
        // The list may not have rebuilt yet after a check this screen holds.
        final isCheckHeld = ref
            .read(heldCheckedItemsProvider)
            .containsKey(item.id);
        if (!isCheckHeld && !ensureAccountMay(ref, RestrictedAction.write)) {
          return;
        }
        final isChecked = item.checked || isCheckHeld;
        final checksLastOpenItem =
            !isChecked &&
            state is ShoppingListScreenOpened &&
            state.openItemCount == 1;
        final result = isChecked ? await uncheck(item) : await check(item);
        if (checksLastOpenItem && result is ShoppingWritten) {
          unawaited(AppHaptics.success());
        }
        showShoppingWriteResult(messenger, translations, result);
      } finally {
        togglingItemIds.remove(item.id);
      }
    }

    return ShoppingListScreenView(
      state: state,
      header: const ShoppingListHeader(),
      statusLine: ShoppingListStatusLine(shownStatus: shownSyncStatus),
      entryPlaceholder: examples[exampleCounter % examples.length],
      isOffline: !ref.watch(networkAvailableProvider),
      onCreateList: () => unawaited(openCreateShoppingListDialog(context, ref)),
      onSubmitEntry: (text) {
        if (state case ShoppingListScreenOpened(:final listId)) {
          unawaited(_submitEntry(ref, messenger, translations, listId, text));
        }
      },
      onLockedEntryTap: mayWrite
          ? null
          : () => ensureAccountMay(ref, RestrictedAction.write),
      itemActions: (
        onToggleChecked: (item) => unawaited(toggleChecked(item)),
        onOpenMenu: (item) {
          if (state case ShoppingListScreenOpened(:final listId)) {
            unawaited(
              openShoppingItemMenu(
                context,
                ref,
                listId,
                item,
                lastChangedBy: people[item.changedBy],
                isWaitingToSync: markedItemIds.contains(item.id),
              ),
            );
          }
        },
        onEdit: (item) {
          if (state case ShoppingListScreenOpened(:final listId)) {
            unawaited(openShoppingItemEditor(context, ref, listId, item));
          }
        },
        onDelete: (item) async =>
            await deleteShoppingItemWithUndo(ref, messenger, translations, item)
                is ShoppingWritten,
      ),
      onToggleCategory: (category) => unawaited(
        ref.read(collapsedShoppingCategoriesProvider.notifier).toggle(category),
      ),
      onToggleCheckedSection: () =>
          unawaited(ref.read(checkedSectionExpandedProvider.notifier).toggle()),
      onClearChecked: () {
        if (state case final ShoppingListScreenOpened opened) {
          unawaited(
            removeCheckedItemsWithUndo(ref, messenger, translations, opened),
          );
        }
      },
      onRefresh: () => ref.read(syncSchedulerProvider).syncNow(),
      people: people,
      waitingItemIds: markedItemIds,
      scrollController: useShoppingListScrollController(context, ref),
    );
  }

  Future<void> _submitEntry(
    WidgetRef ref,
    ScaffoldMessengerState messenger,
    Translations translations,
    String listId,
    String text,
  ) async {
    final exampleCounter = ref.read(
      shoppingEntryExampleCounterProvider.notifier,
    );
    final result = await ref
        .read(shoppingItemEntryProvider)
        .submit(listId: listId, text: text);
    if (result is ShoppingWritten) {
      unawaited(AppHaptics.confirmation());
      exampleCounter.advance();
    }
    if (result != null) {
      showShoppingWriteResult(messenger, translations, result);
    }
  }
}
