import 'dart:async';

import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/lists/list_recency_order.dart';
import '../../models/lists/shopping_list_choices.dart';
import '../../models/writing/shopping_limits.dart';
import '../../providers/lists/opened_shopping_list_provider.dart';
import '../../providers/lists/shopping_list_choices_provider.dart';
import '../../providers/lists/shopping_list_opened_times_provider.dart';
import '../../views/lists/shopping_list_switcher_view.dart';
import '../dialogs/shopping_list_dialogs.dart';
import 'shopping_list_overlays.dart';

const _unavailableChoices = ShoppingListChoices(
  lists: [],
  openedListId: null,
  canCreateList: false,
  isAtOwnListLimit: false,
);

class ShoppingListSwitcherSheet extends HookConsumerWidget {
  const ShoppingListSwitcherSheet({
    required this.close,
    required this.createList,
    required this.joinList,
    super.key,
  });

  final ValueChanged<AsyncCallback?> close;

  /// Like [joinList] it runs after the sheet closed, so it must not use
  /// anything of this sheet.
  final AsyncCallback createList;
  final AsyncCallback joinList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Opening a list records its time; the order stays as it was when the
    // sheet opened, so the rows do not jump while it closes.
    final openedTimes = useMemoized(
      () => ref.read(shoppingListOpenedTimesProvider),
    );
    final unorderedChoices =
        ref.watch(shoppingListChoicesProvider) ?? _unavailableChoices;
    final choices = unorderedChoices.copyWith(
      lists: sortByRecentlyOpened(unorderedChoices.lists, openedTimes),
    );
    final openedList = ref.read(openedShoppingListProvider.notifier);
    final vanished = ref.watch(
      openedShoppingListProvider.select((state) => state.notice),
    );
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? false;
    if (vanished != null && !vanished.isShown && isCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        openedList.markNoticeShown();
      });
    }
    return ShoppingListSwitcherView(
      choices: choices,
      ownListLimit: maxOwnListsPerAccount,
      vanished: vanished,
      onOpenList: (listId) {
        openedList.open(listId);
        close(null);
      },
      onCreateList: () => close(createList),
      onJoinList: () => close(joinList),
      onRenameList: (listId) {
        final list = choices.lists
            .where((list) => list.id == listId)
            .firstOrNull;
        if (list == null) {
          return;
        }
        unawaited(
          openRenameShoppingListDialog(
            context,
            ref,
            listId: listId,
            currentName: list.name,
            routeSettings: listId == choices.openedListId
                ? shoppingListOverlaySettings
                : null,
          ),
        );
      },
      onClosed: openedList.acknowledgeNotice,
    );
  }
}
