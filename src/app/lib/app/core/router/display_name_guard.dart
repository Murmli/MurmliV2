import 'dart:async';

import 'package:auto_route/auto_route.dart';

import 'app_router.dart';

class DisplayNameGuard extends AutoRouteGuard {
  DisplayNameGuard({required this.isDisplayNameStepDue});

  final bool Function() isDisplayNameStepDue;

  @override
  void onNavigation(NavigationResolver resolver, StackRouter router) {
    if (!isDisplayNameStepDue()) {
      resolver.next();
      return;
    }
    unawaited(router.replaceAll([const DisplayNameRoute()]));
    resolver.next(false);
  }
}
