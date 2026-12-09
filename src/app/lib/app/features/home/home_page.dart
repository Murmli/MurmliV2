import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../ui_kit/components/navigation/floating_navigation_bar.dart';
import '../shopping_list/widgets/screen/shopping_list_header.dart';
import 'home_tab.dart';
import 'widgets/home_header.dart';

@RoutePage()
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return AutoTabsRouter(
      routes: [for (final tab in HomeTab.values) tab.route],
      builder: (context, child) {
        final tabsRouter = AutoTabsRouter.of(context);
        final activeTab = HomeTab.values[tabsRouter.activeIndex];
        return Scaffold(
          extendBody: true,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                if (activeTab == HomeTab.shoppingList)
                  const ShoppingListHeader()
                else
                  HomeHeader(title: activeTab.title(context.t)),
                Expanded(child: child),
              ],
            ),
          ),
          bottomNavigationBar: FloatingNavigationBar(
            items: [
              for (final tab in HomeTab.values)
                FloatingNavigationItem(
                  icon: tab.icon,
                  label: tab.label(context.t),
                  variant: tab == HomeTab.chat
                      ? FloatingNavigationItemVariant.prominent
                      : FloatingNavigationItemVariant.standard,
                ),
            ],
            selectedIndex: tabsRouter.activeIndex,
            onSelected: tabsRouter.setActiveIndex,
          ),
        );
      },
    );
  }
}
