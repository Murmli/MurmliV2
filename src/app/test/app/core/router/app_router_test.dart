import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/features/home/home_page.dart';
import 'package:app/app/features/home/home_tab.dart';
import 'package:app/app/features/home/tabs/chat_page.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/shopping_list/shopping_category_order_page.dart';
import 'package:app/app/ui_kit/components/navigation/floating_navigation_bar.dart';
import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pump/pump_app.dart';

void main() {
  group('AppRouter', () {
    testWidgets('start while signed out shows the onboarding page', (
      tester,
    ) async {
      await pumpApp(tester);

      expect(find.byType(OnboardingPage), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);
    });

    testWidgets('start while signed in shows home with the chat tab active', (
      tester,
    ) async {
      await pumpApp(tester, signedInAccount: const Account(id: 'account'));

      expect(find.byType(OnboardingPage), findsNothing);
      expect(find.byType(ChatPage), findsOneWidget);
      expect(
        tester
            .widget<FloatingNavigationBar>(find.byType(FloatingNavigationBar))
            .selectedIndex,
        HomeTab.chat.index,
      );
    });

    testWidgets(
      'start with a stored session that auth rejects shows the onboarding page',
      (tester) async {
        await pumpApp(
          tester,
          signedInAccount: const Account(id: 'account'),
          respondFromAuth: (_) async => ResponseBody.fromString('', 401),
        );

        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(find.byType(HomePage), findsNothing);
      },
    );

    testWidgets(
      'navigating to settings while signed out shows the onboarding page',
      (tester) async {
        await pumpApp(tester);

        unawaited(
          tester
              .element(find.byType(OnboardingPage))
              .router
              .push(const SettingsRoute()),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SettingsPage), findsNothing);
        expect(find.byType(OnboardingPage), findsOneWidget);
      },
    );

    testWidgets(
      'navigating to the category sort page while signed out shows the '
      'onboarding page',
      (tester) async {
        await pumpApp(tester);

        unawaited(
          tester
              .element(find.byType(OnboardingPage))
              .router
              .push(const ShoppingCategoryOrderRoute()),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ShoppingCategoryOrderPage), findsNothing);
        expect(find.byType(OnboardingPage), findsOneWidget);
      },
    );
  });
}
