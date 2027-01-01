import 'dart:async';

import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/report/purchase_reporter_provider.dart';
import 'package:app/app/core/purchases/sdk/purchases_failure.dart';
import 'package:app/app/core/purchases/sdk/purchases_gateway_provider.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_provider.dart';
import 'package:app/app/core/purchases/subscription/subscription_status.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/features/credits/models/restriction/restricted_action.dart';
import 'package:app/app/features/credits/paywall_page.dart';
import 'package:app/app/features/credits/widgets/credits_screen.dart';
import 'package:app/app/features/credits/widgets/restriction/show_account_restriction.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/members/members_sheet.dart';
import 'package:app/app/features/shopping_list/widgets/sheets/shopping_list_overlays.dart';
import 'package:app/app/features/shopping_list/widgets/sheets/shopping_list_switcher_sheet.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../helpers/account_statuses.dart';
import '../../../../../helpers/authentication.dart';
import '../../../../../helpers/fakes/purchases_gateway.dart';
import '../../../../../helpers/page_stack.dart';
import '../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../helpers/shopping_list/shared_list_tab.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../../shopping_list/data/lists/drift_shopping_list_repository_test.dart'
    show listBlock, otherMember;
import '../subscription/subscription_test_setup.dart';

/// A card for a waiting purchase keeps its progress indicator running.
Future<void> settle(WidgetTester tester) =>
    pumpBounded(tester, maximum: const Duration(seconds: 1));

void main() {
  final texts = AppLocale.de.buildSync().accountRestriction;
  final hint = find.byType(ConfirmationDialog);
  const paywallStack = [HomeRoute.name, PaywallRoute.name];
  const creditsStack = [HomeRoute.name, CreditsRoute.name];
  late ProviderContainer container;

  Future<void> startPurchasesSdk(
    WidgetTester tester, {
    bool isUsable = true,
    CustomerSubscription? subscription,
  }) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) async => null,
    );
    final gateway =
        container.read(purchasesGatewayProvider) as FakePurchasesGateway;
    if (!isUsable) {
      gateway.failure = const PurchasesFailure('networkError');
    }
    if (subscription != null) {
      gateway.subscription = subscription;
    }
    recordAuthenticationRequests(
      container,
      respondFromApi: (_) async =>
          jsonResponse({'id': shoppingListTestAccount.id}),
    );
    container.listen(purchasesAccountProvider, (_, _) {});
    await tester.pumpAndSettle();
    expect(container.read(purchasesAccountProvider).isSdkUsable, isUsable);
  }

  Future<void> openTab(
    WidgetTester tester, {
    AccountStatus? status = readOnlyStatus,
    PurchaseReportProgress progress = PurchaseReportProgress.none,
    bool isSdkUsable = true,
    CustomerSubscription? subscription,
  }) async {
    container = await openShoppingListTab(
      tester,
      overrides: [
        purchaseReporterProvider.overrideWith(
          () => RecordingPurchaseReporter(progress),
        ),
      ],
    );
    await startPurchasesSdk(
      tester,
      isUsable: isSdkUsable,
      subscription: subscription,
    );
    if (status != null) {
      await storeAccountStatus(tester, container, status);
    }
  }

  Future<bool> attempt(
    WidgetTester tester, {
    RestrictedAction action = RestrictedAction.write,
    Finder? from,
  }) async {
    final ref = from == null
        ? shoppingListScreenContext(tester).$2
        : tester.element(from) as WidgetRef;
    final isAllowed = ensureAccountMay(ref, action);
    await settle(tester);
    return isAllowed;
  }

  Future<void> tapInHint(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: hint, matching: find.text(label)));
    await settle(tester);
  }

  Future<void> openSharedTab(WidgetTester tester) async {
    final server = FakeInvitationServer();
    container = await openSharedListTab(
      tester,
      server,
      scopes: [
        listBlock('list', 'Alpha', otherMembers: [otherMember('ben', 'Ben')]),
        listBlock('other-list', 'Beta'),
      ],
      listId: 'list',
    );
    await startPurchasesSdk(tester);
    await storeAccountStatus(tester, container, readOnlyStatus);
  }

  Future<void> openSwitcher(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(HomeHeader),
        matching: find.text('Alpha'),
      ),
    );
    await settle(tester);
    expect(find.byType(ShoppingListSwitcherSheet), findsOneWidget);
  }

  group('ensureAccountMay', () {
    testWidgets('allows what the account may do and opens nothing', (
      tester,
    ) async {
      await openTab(tester, status: onlyWritingStatus);

      expect(await attempt(tester), isTrue);
      expect(hint, findsNothing);
      for (final action in [
        RestrictedAction.share,
        RestrictedAction.takeOverOwnership,
      ]) {
        expect(await attempt(tester, action: action), isFalse);
        await tapInHint(tester, texts.close);
      }
    });

    testWidgets('allows everything while the status is unknown', (
      tester,
    ) async {
      await openTab(tester, status: null);

      for (final action in RestrictedAction.values) {
        expect(await attempt(tester, action: action), isTrue);
      }
      expect(hint, findsNothing);
    });

    for (final (action, title) in [
      (RestrictedAction.write, texts.titles.write),
      (RestrictedAction.share, texts.titles.share),
      (RestrictedAction.takeOverOwnership, texts.titles.takeOverOwnership),
    ]) {
      testWidgets('says that ${action.name} is not possible', (tester) async {
        await openTab(tester);

        expect(await attempt(tester, action: action), isFalse);
        expect(find.text(title), findsOneWidget);
      });
    }

    testWidgets('shows the hint although the SDK reports a running '
        'subscription', (tester) async {
      await openTab(
        tester,
        subscription: CustomerSubscription(
          requestedAt: requestedAt,
          latest: LatestSubscription(
            endsAt: DateTime.utc(2200),
            isCancelled: false,
            hasBillingIssue: false,
          ),
        ),
      );
      expect(
        container.read(purchasesAccountProvider).subscription,
        isA<RunningSubscription>(),
      );

      expect(await attempt(tester), isFalse);
      expect(hint, findsOneWidget);
    });

    testWidgets('opens one hint for two attempts and another one after it is '
        'closed', (tester) async {
      await openTab(tester);
      final (_, ref) = shoppingListScreenContext(tester);

      expect(ensureAccountMay(ref, RestrictedAction.write), isFalse);
      expect(ensureAccountMay(ref, RestrictedAction.share), isFalse);
      await settle(tester);
      expect(hint, findsOneWidget);

      await tapInHint(tester, texts.close);
      expect(hint, findsNothing);
      expect(await attempt(tester), isFalse);
      expect(hint, findsOneWidget);
    });

    testWidgets('a hint closed from outside does not keep the next one from '
        'opening', (tester) async {
      await openTab(tester);
      await attempt(tester);
      container.read(appRouterProvider).popUntilRouteWithName(HomeRoute.name);
      await settle(tester);
      expect(hint, findsNothing);

      await attempt(tester);
      expect(hint, findsOneWidget);
    });
  });

  group('the hint', () {
    final messages = texts.messages;
    final (:none, :waiting, :takesLonger) = (
      none: PurchaseReportProgress.none,
      waiting: PurchaseReportProgress.waiting,
      takesLonger: PurchaseReportProgress.takesLonger,
    );
    final lockedStatuses = [
      for (final reason in ['subscription', 'credits', 'none'])
        refundLockedStatus.copyWith(reason: reason),
    ];

    for (final (status, progress, message, label, stack) in [
      for (final locked in lockedStatuses) ...[
        (
          locked,
          waiting,
          messages.refundLocked,
          texts.toPurchase,
          creditsStack,
        ),
        (
          locked,
          none,
          messages.refundLocked,
          texts.toSubscription,
          paywallStack,
        ),
      ],
      for (final progress in [waiting, takesLonger])
        (
          readOnlyStatus,
          progress,
          messages.purchaseConfirming,
          texts.toPurchase,
          creditsStack,
        ),
      (
        readOnlyStatus,
        none,
        messages.withoutSubscription,
        texts.toSubscription,
        paywallStack,
      ),
      (
        creditsStatus.copyWith(mayWrite: false),
        none,
        messages.withCredits,
        texts.toSubscription,
        paywallStack,
      ),
      (
        readOnlyStatus.copyWith(reason: 'somethingNew'),
        none,
        messages.general,
        texts.toSubscription,
        paywallStack,
      ),
    ]) {
      testWidgets('with the reason ${status.reason}, refund lock '
          '${status.refundLocked} and purchase ${progress.name} leads to '
          '${stack.last}', (tester) async {
        await openTab(tester, status: status, progress: progress);
        await attempt(tester);
        expect(find.text(message), findsOneWidget);

        await tapInHint(tester, label);
        expect(hint, findsNothing);
        expect(pageStackOf(container), stack);
      });
    }

    testWidgets('leads to the credits page while the SDK is not usable', (
      tester,
    ) async {
      await openTab(tester, isSdkUsable: false);
      await attempt(tester);
      await tapInHint(tester, texts.toSubscription);

      expect(pageStackOf(container), creditsStack);
    });

    testWidgets('opens nothing once the right is back', (tester) async {
      await openTab(tester);
      await attempt(tester);
      await storeAccountStatus(tester, container, creditsStatus);
      expect(hint, findsOneWidget);
      await tapInHint(tester, texts.toSubscription);

      expect(hint, findsNothing);
      expect(pageStackOf(container), [HomeRoute.name]);
    });

    testWidgets('leads to the credits page when a purchase started to wait '
        'while it was open', (tester) async {
      await openTab(tester);
      await attempt(tester);
      container.read(purchaseReporterProvider.notifier).state = waiting;
      await settle(tester);
      await tapInHint(tester, texts.toSubscription);

      expect(pageStackOf(container), creditsStack);
    });

    testWidgets('leads nowhere when it is closed', (tester) async {
      await openTab(tester);
      await attempt(tester);
      await tapInHint(tester, texts.close);

      expect(hint, findsNothing);
      expect(pageStackOf(container), [HomeRoute.name]);
    });

    testWidgets('opens no second credits page above the current one', (
      tester,
    ) async {
      await openTab(tester, progress: waiting);
      unawaited(container.read(appRouterProvider).push(const CreditsRoute()));
      await settle(tester);
      await attempt(tester, from: find.byType(CreditsScreen));
      await tapInHint(tester, texts.toPurchase);

      expect(hint, findsNothing);
      expect(pageStackOf(container), creditsStack);
    });
  });

  group('above a sheet of the list, the way to the subscription closes', () {
    Future<void> expectOnlyPaywallAboveList(WidgetTester tester) async {
      expect(pageStackOf(container), paywallStack);
      expect(
        ModalRoute.of(tester.element(find.byType(PaywallPage)))!.isCurrent,
        isTrue,
      );
      unawaited(container.read(appRouterProvider).maybePop());
      await settle(tester);
      expect(pageStackOf(container), [HomeRoute.name]);
      expect(find.byType(MembersSheet), findsNothing);
      expect(find.byType(ShoppingListSwitcherSheet), findsNothing);
    }

    testWidgets('the members sheet', (tester) async {
      await openSharedTab(tester);
      await tapMemberCircles(tester);
      await attempt(tester, from: find.byType(MembersSheet));
      expect(find.byType(MembersSheet), findsOneWidget);
      await tapInHint(tester, texts.toSubscription);

      await expectOnlyPaywallAboveList(tester);
    });

    testWidgets('the switcher', (tester) async {
      await openSharedTab(tester);
      await openSwitcher(tester);
      await attempt(tester, from: find.byType(ShoppingListSwitcherSheet));
      await tapInHint(tester, texts.toSubscription);

      await expectOnlyPaywallAboveList(tester);
    });

    testWidgets('the members sheet without a hint before it', (tester) async {
      await openSharedTab(tester);
      await tapMemberCircles(tester);
      openSubscription(container, RestrictedAction.share);
      await settle(tester);

      await expectOnlyPaywallAboveList(tester);
    });
  });

  testWidgets('closing the hint leaves the sheet below it open', (
    tester,
  ) async {
    await openSharedTab(tester);
    await tapMemberCircles(tester);
    await attempt(tester, from: find.byType(MembersSheet));
    await tapInHint(tester, texts.close);

    expect(find.byType(MembersSheet), findsOneWidget);
    expect(pageStackOf(container), [HomeRoute.name]);
  });

  testWidgets('a list that vanishes takes its sheet and the hint above it '
      'along', (tester) async {
    await openSharedTab(tester);
    await tapMemberCircles(tester);
    await attempt(tester, from: find.byType(MembersSheet));
    closeShoppingListOverlays(shoppingListScreenContext(tester).$2);
    await settle(tester);

    expect(hint, findsNothing);
    expect(find.byType(MembersSheet), findsNothing);
  });
}
