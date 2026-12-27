import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../shopping_list/widgets/feedback/shopping_sync_notice_listener.dart';
import '../shopping_list/widgets/sharing/pending_invitation_listener.dart';
import 'home_tab.dart';
import 'widgets/home_header.dart';
import 'widgets/home_navigation_bar.dart';

@RoutePage()
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ShoppingSyncNoticeListener(
      child: PendingInvitationListener(
        child: AutoTabsRouter(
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
                    if (activeTab != HomeTab.shoppingList)
                      HomeHeader(title: activeTab.title(context.t)),
                    Expanded(child: child),
                  ],
                ),
              ),
              bottomNavigationBar: HomeNavigationBar(tabsRouter: tabsRouter),
            );
          },
        ),
      ),
    );
  }
}
