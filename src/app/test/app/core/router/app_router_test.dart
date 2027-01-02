import 'dart:async';

import 'package:app/app/core/account_profile/account_profile.dart';
import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_round_outcome.dart';
import 'package:app/app/features/credits/credits_page.dart';
import 'package:app/app/features/credits/customer_center_page.dart';
import 'package:app/app/features/credits/paywall_page.dart';
import 'package:app/app/features/home/home_page.dart';
import 'package:app/app/features/home/home_tab.dart';
import 'package:app/app/features/home/tabs/chat_page.dart';
import 'package:app/app/features/onboarding/display_name_page.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/shopping_list/shopping_category_order_page.dart';
import 'package:app/app/ui_kit/components/navigation/floating_navigation_bar.dart';
import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/account_profiles.dart';
import '../../../helpers/authentication.dart';
import '../../../helpers/pump/pump_app.dart';
import '../sync/sync_test_setup.dart';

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

    testWidgets(
      'navigating to the credits page while signed out shows the onboarding '
      'page',
      (tester) async {
        await pumpApp(tester);

        unawaited(
          tester
              .element(find.byType(OnboardingPage))
              .router
              .push(const CreditsRoute()),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CreditsPage), findsNothing);
        expect(find.byType(OnboardingPage), findsOneWidget);
      },
    );

    for (final (description, route, page) in [
      ('paywall', const PaywallRoute(), PaywallPage),
      ('customer center', const CustomerCenterRoute(), CustomerCenterPage),
    ]) {
      testWidgets(
        'navigating to the $description while signed out shows the onboarding '
        'page',
        (tester) async {
          await pumpApp(tester);

          unawaited(
            tester
                .element(find.byType(OnboardingPage))
                .router
                .push<Object?>(route),
          );
          await tester.pumpAndSettle();

          expect(find.byType(page), findsNothing);
          expect(find.byType(OnboardingPage), findsOneWidget);
        },
      );
    }

    Future<ProviderContainer> pumpWithProfile(
      WidgetTester tester,
      AccountProfile? profile, {
      bool networkAvailable = true,
    }) => pumpApp(
      tester,
      signedInAccount: const Account(id: 'account'),
      profile: profile,
      networkAvailable: networkAvailable,
    );

    testWidgets('start with an unconfirmed name shows the name step', (
      tester,
    ) async {
      await pumpWithProfile(tester, unconfirmedProfile);

      expect(find.byType(DisplayNamePage), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);
    });

    testWidgets('start with an unknown name shows home', (tester) async {
      await pumpWithProfile(tester, null);

      expect(find.byType(HomePage), findsOneWidget);
      expect(find.byType(DisplayNamePage), findsNothing);
    });

    testWidgets('a sync round that brings an unconfirmed name leads from home '
        'to the name step', (tester) async {
      final container = await pumpWithProfile(tester, null);
      expect(find.byType(HomePage), findsOneWidget);

      recordAuthenticationRequests(
        container,
        respondFromApi: (_) async => jsonResponse({
          'results': const <Object?>[],
          'scopes': [
            scopeBlock(
              personalScopeId,
              fullState: true,
              records: [accountProfileRecord(unconfirmedProfile)],
            ),
          ],
          'removedScopes': const <Object?>[],
          'coversAllScopes': true,
          'token': 'token',
          'hasMore': false,
          'serverTime': DateTime.now().millisecondsSinceEpoch,
          'settings': const {
            'pollIntervalSeconds': 60,
            'maxCommandsPerRequest': 500,
            'maxRequestBytes': 1000000,
          },
        }),
      );
      final outcome = await tester.runAsync(
        container.read(syncCoreProvider).runRound,
      );
      expect(
        outcome,
        const SyncRoundOutcome.completed(runAgainImmediately: false),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DisplayNamePage), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);
    });

    testWidgets('start offline with an unconfirmed name shows home, and the '
        'returning network leads from an open page to the name step', (
      tester,
    ) async {
      final container = await pumpWithProfile(
        tester,
        unconfirmedProfile,
        networkAvailable: false,
      );
      expect(find.byType(HomePage), findsOneWidget);
      unawaited(
        tester
            .element(find.byType(HomePage))
            .router
            .push(const SettingsRoute()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);

      container.read(networkAvailableProvider.notifier).state = true;
      await tester.pumpAndSettle();

      expect(find.byType(DisplayNamePage), findsOneWidget);
      expect(find.byType(SettingsPage), findsNothing);
    });

    testWidgets('a returning network keeps the open name step with its text', (
      tester,
    ) async {
      final container = await pumpWithProfile(tester, unconfirmedProfile);
      await tester.enterText(find.byType(TextField), 'Anna');

      container.read(networkAvailableProvider.notifier).state = false;
      await tester.pumpAndSettle();
      container.read(networkAvailableProvider.notifier).state = true;
      await tester.pumpAndSettle();

      expect(find.byType(DisplayNamePage), findsOneWidget);
      expect(find.text('Anna'), findsOneWidget);
    });

    testWidgets('navigating to settings with an unconfirmed name shows the '
        'name step', (tester) async {
      await pumpWithProfile(tester, unconfirmedProfile);

      unawaited(
        tester
            .element(find.byType(DisplayNamePage))
            .router
            .push(const SettingsRoute()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPage), findsNothing);
      expect(find.byType(DisplayNamePage), findsOneWidget);
    });
  });
}
