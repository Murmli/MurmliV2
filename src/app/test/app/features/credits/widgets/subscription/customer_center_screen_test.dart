import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/features/credits/credits_page.dart';
import 'package:app/app/features/credits/customer_center_page.dart';
import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';

import 'subscription_test_setup.dart';

void main() {
  late SubscriptionPageApp app;

  Future<CustomerCenterView> openCustomerCenter(WidgetTester tester) async {
    app = SubscriptionPageApp(tester);
    await app.open(const CustomerCenterRoute());
    return tester.widget(find.byType(CustomerCenterView));
  }

  void expectOnlyCreditsPage() {
    expect(find.byType(CustomerCenterPage), findsNothing);
    expect(find.byType(CreditsPage), findsOneWidget);
  }

  for (final (description, finish) in [
    (
      'a completed restore',
      (CustomerCenterView view) => view.onRestoreCompleted!(customerInfo()),
    ),
    (
      'an accepted offer',
      (CustomerCenterView view) => view.onPromotionalOfferSucceeded!(
        customerInfo(),
        storeTransaction,
        'offer',
      ),
    ),
  ]) {
    testWidgets('$description is reported', (tester) async {
      final view = await openCustomerCenter(tester);
      finish(view);

      expect(app.reporter.reported, [
        CustomerSubscription(requestedAt: requestedAt),
      ]);
    });
  }

  for (final code in [
    PurchasesErrorCode.receiptAlreadyInUseError,
    PurchasesErrorCode.receiptInUseByOtherSubscriberError,
  ]) {
    testWidgets('a restore failed with ${code.name} is explained once the page '
        'is closed', (tester) async {
      final view = await openCustomerCenter(tester);
      view.onRestoreFailed!(purchasesError(code));
      await tester.pumpAndSettle();
      expect(find.byType(MessageDialog), findsNothing);

      view.onDismiss!();
      await tester.pumpAndSettle();
      expectOnlyCreditsPage();
      expect(find.text(noticeTexts.otherAccount.title), findsOneWidget);
      expect(app.reporter.reported, isEmpty);
    });
  }

  for (final (description, close) in [
    (
      'the close button',
      (WidgetTester tester, CustomerCenterView view) async => view.onDismiss!(),
    ),
    (
      'going back',
      (WidgetTester tester, CustomerCenterView view) =>
          tester.binding.handlePopRoute(),
    ),
  ]) {
    testWidgets('closing with $description reads the subscription past the '
        'cache of the SDK', (tester) async {
      final view = await openCustomerCenter(tester);
      app.gateway.calls.clear();
      await tester.pumpAndSettle();
      expect(app.gateway.calls, isEmpty);

      await close(tester, view);
      await tester.pumpAndSettle();
      expectOnlyCreditsPage();
      expect(app.gateway.calls, ['read fresh']);
    });
  }

  testWidgets('without a usable SDK the page closes and never builds the '
      'customer center', (tester) async {
    final builtTypes = <Type>{};
    debugOnRebuildDirtyWidget = (element, _) =>
        builtTypes.add(element.widget.runtimeType);
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    app = SubscriptionPageApp(tester);
    await app.open(const CustomerCenterRoute(), isSdkUsable: false);
    debugOnRebuildDirtyWidget = null;

    expect(builtTypes, contains(CustomerCenterPage));
    expect(builtTypes, isNot(contains(CustomerCenterView)));
    expectOnlyCreditsPage();
  });
}
