import 'dart:async';

import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/features/credits/credits_page.dart';
import 'package:app/app/features/credits/paywall_page.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';

import '../../../../../helpers/page_stack.dart';
import 'subscription_test_setup.dart';

void main() {
  late SubscriptionPageApp app;

  Future<PaywallView> openPaywall(WidgetTester tester) async {
    app = SubscriptionPageApp(tester);
    await app.open(const PaywallRoute());
    return tester.widget(find.byType(PaywallView));
  }

  void expectOnlyCreditsPage() {
    expect(find.byType(PaywallPage), findsNothing);
    expect(find.byType(CreditsPage), findsOneWidget);
  }

  for (final (description, finish) in [
    (
      'purchase',
      (PaywallView view) =>
          view.onPurchaseCompleted!(customerInfo(), storeTransaction),
    ),
    ('restore', (PaywallView view) => view.onRestoreCompleted!(customerInfo())),
  ]) {
    testWidgets('a completed $description is reported', (tester) async {
      final view = await openPaywall(tester);
      finish(view);

      expect(app.reporter.reported, [
        CustomerSubscription(requestedAt: requestedAt),
      ]);
    });
  }

  testWidgets('a purchase that completes after the page closed is reported', (
    tester,
  ) async {
    final view = await openPaywall(tester);
    view.onDismiss!();
    await tester.pumpAndSettle();
    view.onPurchaseCompleted!(customerInfo(), storeTransaction);

    expect(app.reporter.reported, hasLength(1));
    expect(
      app.reporter.reportedAccount,
      same(app.container.read(signedInAccountProvider)),
    );
  });

  testWidgets('a completed purchase with unreadable customer data is only '
      'logged, without the data', (tester) async {
    final view = await openPaywall(tester);
    view.onPurchaseCompleted!(
      customerInfo(requestDate: 'unreadable'),
      storeTransaction,
    );

    expect(app.reporter.reported, isEmpty);
    expect(app.log(), contains('customerInfoError'));
    expect(app.log(), isNot(contains('unreadable')));
  });

  for (final (description, fail, code, title, message) in [
    for (final code in [
      PurchasesErrorCode.receiptAlreadyInUseError,
      PurchasesErrorCode.receiptInUseByOtherSubscriberError,
    ]) ...[
      (
        'purchase',
        (PaywallView view) => view.onPurchaseError!,
        code,
        noticeTexts.otherAccount.title,
        noticeTexts.otherAccount.message,
      ),
      (
        'restore',
        (PaywallView view) => view.onRestoreError!,
        code,
        noticeTexts.otherAccount.title,
        noticeTexts.otherAccount.message,
      ),
    ],
    (
      'purchase',
      (PaywallView view) => view.onPurchaseError!,
      PurchasesErrorCode.productAlreadyPurchasedError,
      noticeTexts.alreadyPurchased.title,
      noticeTexts.alreadyPurchased.message,
    ),
  ]) {
    testWidgets('a $description failed with ${code.name} is explained once the '
        'page is closed', (tester) async {
      final view = await openPaywall(tester);
      fail(view)(purchasesError(code));
      await tester.pumpAndSettle();
      expect(find.byType(MessageDialog), findsNothing);

      view.onDismiss!();
      await tester.pumpAndSettle();
      expectOnlyCreditsPage();
      expect(find.text(title), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(app.reporter.reported, isEmpty);
      expect(app.log(), contains(code.name));
      expect(app.log(), isNot(contains('secret')));

      await tester.tap(find.text(noticeTexts.confirm));
      await tester.pumpAndSettle();
      expect(find.byType(MessageDialog), findsNothing);
      expectOnlyCreditsPage();
    });
  }

  for (final code in [
    PurchasesErrorCode.purchaseCancelledError,
    PurchasesErrorCode.paymentPendingError,
    PurchasesErrorCode.networkError,
  ]) {
    testWidgets('a purchase and a restore failed with ${code.name} leave the '
        'explanation to the SDK', (tester) async {
      final view = await openPaywall(tester);
      view.onPurchaseError!(purchasesError(code));
      view.onRestoreError!(purchasesError(code));
      view.onDismiss!();
      await tester.pumpAndSettle();

      expectOnlyCreditsPage();
      expect(find.byType(MessageDialog), findsNothing);
      expect(app.reporter.reported, isEmpty);
    });
  }

  testWidgets('going back shows the notice too, and a dismissal after it '
      'closes nothing else', (tester) async {
    final view = await openPaywall(tester);
    view.onPurchaseError!(
      purchasesError(PurchasesErrorCode.receiptAlreadyInUseError),
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    view.onDismiss!();
    await tester.pumpAndSettle();

    expectOnlyCreditsPage();
    expect(find.text(noticeTexts.otherAccount.title), findsOneWidget);
  });

  for (final (description, finish) in [
    (
      'completed purchase',
      (PaywallView view) =>
          view.onPurchaseCompleted!(customerInfo(), storeTransaction),
    ),
    (
      'completed restore',
      (PaywallView view) => view.onRestoreCompleted!(customerInfo()),
    ),
    ('cancelled purchase', (PaywallView view) => view.onPurchaseCancelled!()),
    (
      'failure without a notice',
      (PaywallView view) =>
          view.onRestoreError!(purchasesError(PurchasesErrorCode.networkError)),
    ),
  ]) {
    testWidgets('a $description after a failure drops its notice', (
      tester,
    ) async {
      final view = await openPaywall(tester);
      view.onPurchaseError!(
        purchasesError(PurchasesErrorCode.receiptAlreadyInUseError),
      );
      finish(view);
      view.onDismiss!();
      await tester.pumpAndSettle();

      expectOnlyCreditsPage();
      expect(find.byType(MessageDialog), findsNothing);
    });
  }

  testWidgets('the end of the session leads to the sign-in without a notice', (
    tester,
  ) async {
    final view = await openPaywall(tester);
    view.onPurchaseError!(
      purchasesError(PurchasesErrorCode.receiptAlreadyInUseError),
    );
    unawaited(app.container.read(signedInAccountProvider.notifier).signOut());
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingPage), findsOneWidget);
    expect(find.byType(PaywallPage), findsNothing);
    expect(find.byType(MessageDialog), findsNothing);
  });

  testWidgets('a repeated dismissal closes only the paywall', (tester) async {
    final view = await openPaywall(tester);
    view.onDismiss!();
    view.onDismiss!();
    await tester.pump();
    view.onDismiss!();
    await tester.pumpAndSettle();
    view.onDismiss!();
    await tester.pumpAndSettle();

    expectOnlyCreditsPage();
  });

  testWidgets('a dismissal under another page closes only the paywall', (
    tester,
  ) async {
    final view = await openPaywall(tester);
    unawaited(
      app.container.read(appRouterProvider).push(const SettingsRoute()),
    );
    await tester.pumpAndSettle();
    view.onDismiss!();
    await tester.pumpAndSettle();

    expect(pageStackOf(app.container), [
      HomeRoute.name,
      CreditsRoute.name,
      SettingsRoute.name,
    ]);
    expect(find.byType(SettingsPage), findsOneWidget);
  });

  testWidgets('without a usable SDK the page closes and never builds the '
      'paywall', (tester) async {
    final builtTypes = <Type>{};
    debugOnRebuildDirtyWidget = (element, _) =>
        builtTypes.add(element.widget.runtimeType);
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    app = SubscriptionPageApp(tester);
    await app.open(const PaywallRoute(), isSdkUsable: false);
    debugOnRebuildDirtyWidget = null;

    expect(builtTypes, contains(PaywallPage));
    expect(builtTypes, isNot(contains(PaywallView)));
    expectOnlyCreditsPage();
  });
}
