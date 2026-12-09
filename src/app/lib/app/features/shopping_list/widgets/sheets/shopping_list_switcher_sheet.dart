import 'dart:async';

import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/lists/shopping_list_choices.dart';
import '../../providers/lists/opened_shopping_list_provider.dart';
import '../../providers/lists/shopping_list_choices_provider.dart';
import '../../views/lists/shopping_list_switcher_view.dart';
import '../dialogs/shopping_list_dialogs.dart';
import 'shopping_list_overlays.dart';

const _unavailableChoices = ShoppingListChoices(
  lists: [],
  openedListId: null,
  canCreateList: false,
);

class ShoppingListSwitcherSheet extends ConsumerWidget {
  const ShoppingListSwitcherSheet({
    required this.close,
    required this.createList,
    super.key,
  });

  final ValueChanged<AsyncCallback?> close;

  /// Runs after the sheet closed, so it must not use anything of this sheet.
  final AsyncCallback createList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choices =
        ref.watch(shoppingListChoicesProvider) ?? _unavailableChoices;
    final openedList = ref.read(openedShoppingListProvider.notifier);
    return ShoppingListSwitcherView(
      choices: choices,
      vanished: ref.watch(
        openedShoppingListProvider.select((state) => state.notice),
      ),
      onOpenList: (listId) {
        openedList.open(listId);
        close(null);
      },
      onCreateList: () => close(createList),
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
