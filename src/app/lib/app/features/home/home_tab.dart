import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../core/router/app_router.dart';
import '../../ui_kit/foundations/app_symbols.dart';

enum HomeTab {
  recipes(icon: Symbols.restaurant_menu_rounded, route: RecipesRoute()),
  planner(icon: Symbols.calendar_today_rounded, route: PlannerRoute()),
  chat(icon: Symbols.auto_awesome_rounded, route: ChatRoute()),
  shoppingList(icon: Symbols.shopping_cart_rounded, route: ShoppingListRoute()),
  calories(icon: Symbols.local_fire_department_rounded, route: CaloriesRoute());

  const HomeTab({required this.icon, required this.route});

  final IconData icon;
  final PageRouteInfo route;

  String label(Translations translations) => switch (this) {
    HomeTab.recipes => translations.home.tabs.recipes.label,
    HomeTab.planner => translations.home.tabs.planner.label,
    HomeTab.chat => translations.home.tabs.chat.label,
    HomeTab.shoppingList => translations.home.tabs.shoppingList.label,
    HomeTab.calories => translations.home.tabs.calories.label,
  };

  String title(Translations translations) => switch (this) {
    HomeTab.recipes => translations.home.tabs.recipes.title,
    HomeTab.planner => translations.home.tabs.planner.title,
    HomeTab.chat => translations.home.tabs.chat.title,
    HomeTab.shoppingList => translations.home.tabs.shoppingList.title,
    HomeTab.calories => translations.home.tabs.calories.title,
  };

  String? teaser(Translations translations) => switch (this) {
    HomeTab.recipes => translations.home.tabs.recipes.teaser,
    HomeTab.planner => translations.home.tabs.planner.teaser,
    HomeTab.chat => translations.home.tabs.chat.teaser,
    HomeTab.shoppingList => null,
    HomeTab.calories => translations.home.tabs.calories.teaser,
  };
}
