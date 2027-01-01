import 'package:material_ui/material_ui.dart';

RouteSettings? overlayRouteSettings(
  BuildContext context,
  RouteSettings? explicit,
) {
  if (explicit != null) {
    return explicit;
  }
  final route = ModalRoute.of(context);
  final name = route?.settings.name;
  if (route is PopupRoute && name != null) {
    return RouteSettings(name: name);
  }
  return null;
}

void closeNamedOverlays(NavigatorState navigator, String routeName) {
  navigator.popUntil(
    (route) => route is! PopupRoute || route.settings.name != routeName,
  );
}

/// Closes every sheet and dialog above the current page, named or not.
void closeAllOverlays(NavigatorState navigator) {
  navigator.popUntil((route) => route is! PopupRoute);
}
