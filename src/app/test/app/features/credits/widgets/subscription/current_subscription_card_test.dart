import 'dart:async';

import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/subscription_store.dart';
import 'package:app/app/features/credits/customer_center_page.dart';
import 'package:app/app/features/credits/paywall_page.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/authentication.dart';
import '../../credits_test_setup.dart';
import 'subscription_test_setup.dart';

void main() {
  final credits = AppLocale.de.buildSync().credits;
  final texts = credits.subscription.card;
  late SubscriptionPageApp app;
  late int creditRequestCount;
  late Answer answerCredits;

  setUp(() {
    creditRequestCount = 0;
    answerCredits = (_) async => jsonResponse(creditsBody(balance: 12));
  });

  CustomerSubscription subscribed({
    bool isCancelled = false,
    bool hasBillingIssue = false,
  }) => CustomerSubscription(
    requestedAt: requestedAt,
    subscriptions: [
      StoreSubscription(
        store: SubscriptionStore.appStore,
        endsAt: DateTime.utc(2200),
        isCancelled: isCancelled,
        billingIssueDetectedAt: hasBillingIssue ? requestedAt : null,
      ),
    ],
  );

  Future<void> openCredits(
    WidgetTester tester, {
    CustomerSubscription? subscription,
    PurchaseReportProgress progress = PurchaseReportProgress.none,
    bool isSdkUsable = true,
  }) async {
    app = SubscriptionPageApp(tester, progress: progress);
    await app.openCredits(
      subscription: subscription,
      isSdkUsable: isSdkUsable,
      respondFromApi: (request) async {
        switch (request.uri.path) {
          case '/v1/credits':
            creditRequestCount++;
            return answerCredits(request);
          case '/v1/credits/bookings':
            return jsonResponse({
              'bookings': const <Object?>[],
              'nextCursor': null,
            });
          default:
            return respondAsApi(request);
        }
      },
    );
  }

  Future<void> tapCard(WidgetTester tester, String title) async {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  testWidgets('without a subscription a tap opens the paywall', (tester) async {
    await openCredits(tester);
    await tapCard(tester, texts.none);

    expect(find.byType(PaywallPage), findsOneWidget);
  });

  for (final (title, subscription, progress) in [
    (texts.active, subscribed(), PurchaseReportProgress.none),
    (
      texts.cancelled,
      subscribed(isCancelled: true),
      PurchaseReportProgress.none,
    ),
    (texts.takesLonger.title, null, PurchaseReportProgress.takesLonger),
  ]) {
    testWidgets('a tap on "$title" opens the customer center', (tester) async {
      await openCredits(tester, subscription: subscription, progress: progress);
      await tapCard(tester, title);

      expect(find.byType(CustomerCenterPage), findsOneWidget);
    });
  }

  for (final (title, progress) in [
    (texts.unavailable.title, PurchaseReportProgress.none),
    (texts.takesLonger.title, PurchaseReportProgress.takesLonger),
  ]) {
    testWidgets('without a usable SDK a tap on "$title" only tries the '
        'subscription and the report again', (tester) async {
      await openCredits(tester, progress: progress, isSdkUsable: false);
      app.gateway.calls.clear();
      app.reporter.reportNowCount = 0;
      creditRequestCount = 0;
      await tapCard(tester, title);

      expect(find.byType(CustomerCenterPage), findsNothing);
      expect(find.byType(PaywallPage), findsNothing);
      expect(app.gateway.calls, isNotEmpty);
      expect(app.reporter.reportNowCount, 1);
      expect(creditRequestCount, 0);
    });
  }

  testWidgets('a subscription with a failed payment is active without a date', (
    tester,
  ) async {
    await openCredits(tester, subscription: subscribed(hasBillingIssue: true));

    expect(find.text(texts.active), findsOneWidget);
    expect(find.textContaining('Verlängert'), findsNothing);
  });

  testWidgets(
    'an unavailable subscription leaves the balance and the history',
    (tester) async {
      await openCredits(tester, isSdkUsable: false);

      expect(find.text(texts.unavailable.title), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(credits.history.empty),
        200,
        scrollable: find.byType(Scrollable).last,
      );
    },
  );

  testWidgets('without credits the card still opens the paywall', (
    tester,
  ) async {
    answerCredits = unavailable;
    await openCredits(tester);
    expect(find.text(credits.errors.failedTitle), findsOneWidget);
    await tapCard(tester, texts.none);

    expect(find.byType(PaywallPage), findsOneWidget);
  });

  testWidgets('while the credits load the card still opens the paywall', (
    tester,
  ) async {
    final answer = Completer<ResponseBody>();
    answerCredits = (_) => answer.future;
    await openCredits(tester);
    expect(find.text(credits.balance.own), findsNothing);
    expect(find.text(credits.errors.failedTitle), findsNothing);
    await tapCard(tester, texts.none);

    expect(find.byType(PaywallPage), findsOneWidget);
    answer.complete(jsonResponse(creditsBody(balance: 12)));
    await tester.pumpAndSettle();
  });

  testWidgets('opening the page and pulling it down read the subscription past '
      'the cache of the SDK and make the report', (tester) async {
    await openCredits(tester);
    expect(app.gateway.calls, ['read fresh']);
    expect(app.reporter.reportNowCount, 1);
    expect(creditRequestCount, 1);

    await tester.fling(find.text(texts.none), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(app.gateway.calls, ['read fresh', 'read fresh']);
    expect(app.reporter.reportNowCount, 2);
    expect(creditRequestCount, 2);
  });
}
