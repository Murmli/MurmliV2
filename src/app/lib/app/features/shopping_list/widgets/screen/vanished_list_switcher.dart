import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/sync/sync_core.dart';
import '../../models/lists/vanished_shopping_list.dart';
import '../../providers/lists/opened_shopping_list_provider.dart';
import '../../providers/lists/ready_shopping_lists_provider.dart';
import '../sheets/shopping_list_overlays.dart';

/// The home route becomes current again while the closing switcher still
/// animates out, so the switcher opens once per notice, not once per
/// visibility change.
void useVanishedListSwitcher(
  BuildContext context,
  WidgetRef ref, {
  required Future<void> Function() openSwitcher,
}) {
  ref.listen(openedShoppingListProvider.select((state) => state.listId), (
    previousListId,
    listId,
  ) {
    final lists = ref.read(readyShoppingListsProvider) ?? const [];
    if (previousListId != null &&
        !lists.any((list) => list.id == previousListId)) {
      closeShoppingListOverlays(ref);
    }
  });
  final notice = ref.watch(
    openedShoppingListProvider.select((state) => state.notice),
  );
  final shownNotice = useRef<VanishedShoppingList?>(null);
  final isVisible =
      AutoTabsRouter.of(context, watch: true).current.name ==
          ShoppingListRoute.name &&
      (ModalRoute.of(context)?.isCurrent ?? false);
  if (notice == null) {
    shownNotice.value = null;
  } else if (isVisible && shownNotice.value != notice) {
    shownNotice.value = notice;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) {
        unawaited(
          ref.read(syncCoreProvider).dismissRemovedScopeNotice(notice.listId),
        );
        unawaited(openSwitcher());
      }
    });
  }
}
