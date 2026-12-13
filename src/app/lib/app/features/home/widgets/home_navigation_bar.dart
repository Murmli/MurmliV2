import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/navigation/floating_navigation_bar.dart';
import '../../shopping_list/providers/screen/shopping_list_scroll_provider.dart';
import '../home_tab.dart';

class HomeNavigationBar extends ConsumerWidget {
  const HomeNavigationBar({required this.tabsRouter, super.key});

  final TabsRouter tabsRouter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offersBackToTop =
        HomeTab.values[tabsRouter.activeIndex] == HomeTab.shoppingList &&
        ref.watch(shoppingListBackToTopAvailableProvider);
    return FloatingNavigationBar(
      items: [
        for (final tab in HomeTab.values)
          FloatingNavigationItem(
            icon: tab.icon,
            label: tab.label(context.t),
            variant: tab == HomeTab.chat
                ? FloatingNavigationItemVariant.prominent
                : FloatingNavigationItemVariant.standard,
            backToTopHint: offersBackToTop && tab == HomeTab.shoppingList
                ? context.t.home.tabs.shoppingList.backToTop
                : null,
          ),
      ],
      selectedIndex: tabsRouter.activeIndex,
      onSelected: tabsRouter.setActiveIndex,
      onReselected: (index) {
        if (HomeTab.values[index] == HomeTab.shoppingList) {
          ref.read(shoppingListScrollToTopRequestsProvider.notifier).request();
        }
      },
    );
  }
}
