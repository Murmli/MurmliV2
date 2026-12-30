import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';

/// Whether the tab is the selected one, also while a page or sheet covers it.
/// Tabs stay alive, so building one says nothing about it.
bool isShoppingListTabSelected(BuildContext context) =>
    AutoTabsRouter.of(context, watch: true).current.name ==
    ShoppingListRoute.name;
