import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../providers/lists/opened_shopping_list_provider.dart';
import '../sheets/shopping_list_overlays.dart';
import 'listen_to_opened_list_removal.dart';

/// Opens the switcher for a notice that no switcher has shown yet.
void useVanishedListSwitcher(
  BuildContext context,
  WidgetRef ref, {
  required Future<void> Function() openSwitcher,
}) {
  listenToOpenedListRemoval(ref, () => closeShoppingListOverlays(ref));
  final hasUnshownNotice = ref.watch(
    openedShoppingListProvider.select(
      (state) => state.notice?.isShown == false,
    ),
  );
  final route = ModalRoute.of(context);
  final isVisible =
      AutoTabsRouter.of(context, watch: true).current.name ==
          ShoppingListRoute.name &&
      (route?.isCurrent ?? false);
  if (hasUnshownNotice && isVisible) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The switcher marks the notice only a frame later, until then its route
      // covers this one and keeps a second callback from opening another.
      if (context.mounted && (route?.isCurrent ?? false)) {
        unawaited(openSwitcher());
      }
    });
  }
}
