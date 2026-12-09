import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router_provider.dart';
import '../../../../ui_kit/components/sheets/overlay_route_settings.dart';

const shoppingListOverlayName = 'shopping-list-overlay';

const shoppingListOverlaySettings = RouteSettings(
  name: shoppingListOverlayName,
);

void closeShoppingListOverlays(WidgetRef ref) {
  final navigator = ref.read(appRouterProvider).navigatorKey.currentState;
  if (navigator != null) {
    closeNamedOverlays(navigator, shoppingListOverlayName);
  }
}
