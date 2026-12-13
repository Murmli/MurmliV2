import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ui_kit/foundations/app_motion.dart';
import '../../providers/lists/opened_shopping_list_provider.dart';
import '../../providers/screen/shopping_list_scroll_provider.dart';

/// Reports how far the opened list is scrolled and scrolls it back to the
/// top on each request from the navigation bar; jumps to the top whenever
/// another list opens.
ScrollController useShoppingListScrollController(
  BuildContext context,
  WidgetRef ref,
) {
  final controller = useScrollController();
  final scrolledAway = ref.read(shoppingListScrolledAwayProvider.notifier);
  useEffect(() {
    void reportOffset() => scrolledAway.reportOffset(controller.offset);
    controller.addListener(reportOffset);
    return () => controller.removeListener(reportOffset);
  }, [controller, scrolledAway]);
  ref.listen(openedShoppingListProvider.select((state) => state.listId), (
    previousListId,
    listId,
  ) {
    if (listId != previousListId && controller.hasClients) {
      controller.jumpTo(0);
    }
  });
  ref.listen(shoppingListScrollToTopRequestsProvider, (_, _) {
    if (!controller.hasClients) {
      return;
    }
    final duration = AppMotion.medium(context);
    if (duration == Duration.zero) {
      controller.jumpTo(0);
    } else {
      unawaited(
        controller.animateTo(0, duration: duration, curve: AppMotion.curve),
      );
    }
  });
  return controller;
}
