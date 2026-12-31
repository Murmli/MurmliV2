import 'package:auto_route/auto_route.dart';

import 'app_router.gr.dart';
import 'display_name_guard.dart';
import 'sign_in_guard.dart';

export 'app_router.gr.dart';

@AutoRouterConfig()
class AppRouter extends RootStackRouter {
  AppRouter({required this.signInGuard, required this.displayNameGuard});

  final SignInGuard signInGuard;
  final DisplayNameGuard displayNameGuard;

  late final _appGuards = [signInGuard, displayNameGuard];

  @override
  List<AutoRoute> get routes => [
    AutoRoute(page: OnboardingRoute.page),
    AutoRoute(page: DisplayNameRoute.page, guards: [signInGuard]),
    AutoRoute(
      page: HomeRoute.page,
      initial: true,
      guards: _appGuards,
      children: [
        AutoRoute(page: RecipesRoute.page),
        AutoRoute(page: PlannerRoute.page),
        AutoRoute(page: ChatRoute.page, initial: true),
        AutoRoute(page: ShoppingListRoute.page),
        AutoRoute(page: CaloriesRoute.page),
      ],
    ),
    AutoRoute(page: SettingsRoute.page, guards: _appGuards),
    AutoRoute(page: AccountRoute.page, guards: _appGuards),
    AutoRoute(page: CreditsRoute.page, guards: _appGuards),
    AutoRoute(page: PaywallRoute.page, guards: _appGuards),
    AutoRoute(page: CustomerCenterRoute.page, guards: _appGuards),
    AutoRoute(page: ShoppingCategoryOrderRoute.page, guards: _appGuards),
    AutoRoute(page: JoinListRoute.page, guards: _appGuards),
  ];
}
