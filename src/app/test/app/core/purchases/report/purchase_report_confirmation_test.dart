import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/subscription/customer_subscription.dart';
import 'package:app/app/core/purchases/subscription/subscription_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../../helpers/authentication.dart';
import '../../../features/credits/credits_test_setup.dart' show unavailable;
import 'purchase_report_test_setup.dart';

const _none = PurchaseReportProgress.none;
const _waiting = PurchaseReportProgress.waiting;
const _takesLonger = PurchaseReportProgress.takesLonger;

void main() {
  purchaseReportTest('a purchase waits until a sync after its report brings '
      'the subscription', (app) {
    app
      ..start()
      ..status = subscriptionStatus
      ..purchase();
    expect(app.progress, _waiting);

    app.elapse(const Duration(seconds: 10));

    expect(app.progress, _none);
    expect(app.reports, hasLength(1));
    expect(app.storedReports(), isEmpty);
  });

  purchaseReportTest('a report that changed nothing still counts once the '
      'subscription arrives', (app) {
    app
      ..start()
      ..answerPurchase = ((_) async =>
          jsonResponse({'subscriptionChanged': false}))
      ..purchase()
      ..elapse(const Duration(milliseconds: 100));
    expect(app.progress, _waiting);

    app
      ..status = subscriptionStatus
      ..synchronize();

    expect(app.progress, _none);
    expect(app.reports, hasLength(1));
  });

  purchaseReportTest('a subscription from a sync before the acceptance '
      'confirms nothing', (app) {
    app
      ..status = subscriptionStatus
      ..start()
      ..answerSync = unavailable
      ..purchase()
      ..elapse(const Duration(milliseconds: 100));
    expect(app.storedReports().single.acceptedAt, isNotNull);
    app.gateway.report(app.subscribed());
    app.elapse(Duration.zero);
    expect(app.progress, _waiting);

    app
      ..answerSync = null
      ..synchronize();
    expect(app.progress, _none);
  });

  purchaseReportTest('after an accepted report that takes longer, a sync with '
      'the subscription confirms without another report', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(allAttempts);
    expect(app.progress, _takesLonger);
    app.requests.clear();

    app
      ..status = subscriptionStatus
      ..synchronize()
      ..elapse(const Duration(minutes: 5));

    expect(app.progress, _none);
    expect(app.reports, isEmpty);
  });

  purchaseReportTest('after only failed reports, a sync with the subscription '
      'sends exactly one report and then confirms', (app) {
    app
      ..start()
      ..answerPurchase = unavailable
      ..purchase()
      ..elapse(allAttempts);
    expect(app.progress, _takesLonger);
    app.requests.clear();

    app
      ..answerPurchase = accept
      ..status = subscriptionStatus
      ..synchronize()
      ..elapse(const Duration(minutes: 5));

    expect(app.reports, hasLength(1));
    expect(app.progress, _none);
  });

  purchaseReportTest('customer data without a subscription ends the wait only '
      'when it is newer than the purchase', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(const Duration(milliseconds: 100));

    app.gateway.report(app.unsubscribed(age: const Duration(minutes: 1)));
    app.elapse(Duration.zero);
    expect(app.progress, _waiting);

    app.gateway.report(app.unsubscribed());
    app.elapse(Duration.zero);
    expect(app.progress, _none);
    expect(app.storedReports(), isEmpty);
  });

  purchaseReportTest('a purchase refuted before its report was accepted is '
      'still reported, without a wait', (app) {
    app
      ..start()
      ..answerPurchase = unavailable
      ..purchase()
      ..elapse(const Duration(milliseconds: 100));
    app.gateway.report(app.unsubscribed());
    app.elapse(Duration.zero);
    expect(app.progress, _none);
    expect(app.storedReports().single.awaitsConfirmation, isFalse);
    app.requests.clear();

    app
      ..answerPurchase = accept
      ..elapse(const Duration(seconds: 2));

    expect(app.reports, hasLength(1));
    expect(app.storedReports(), isEmpty);
  });

  purchaseReportTest('a restore without a subscription is reported without a '
      'wait', (app) {
    app
      ..start()
      ..complete(app.unsubscribed());
    expect(app.progress, _none);

    app.elapse(const Duration(seconds: 1));

    expect(app.reports, hasLength(1));
    expect(app.storedReports(), isEmpty);
    expect(app.creditRequestCount, 0);
  });

  purchaseReportTest('a restore with older data than the open purchase reports '
      'again and keeps the wait', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(const Duration(milliseconds: 100))
      ..requests.clear()
      ..complete(app.unsubscribed(age: const Duration(minutes: 1)))
      ..elapse(const Duration(milliseconds: 100));

    expect(app.reports, hasLength(1));
    expect(app.progress, _waiting);
  });

  purchaseReportTest('a new purchase replaces one that takes longer', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(allAttempts)
      ..answerPurchase = unavailable
      ..requests.clear()
      ..purchase()
      ..elapse(const Duration(milliseconds: 100));

    expect(app.progress, _waiting);
    expect(app.storedReports().single.acceptedAt, isNull);
    app.elapse(allAttempts);
    expect(app.reports, hasLength(6));
  });

  group('a subscription only the SDK knows', () {
    purchaseReportTest('is reported and awaited', (app) {
      app
        ..start(customer: app.subscribed())
        ..elapse(const Duration(milliseconds: 100));

      expect(app.reports, hasLength(1));
      expect(app.progress, _waiting);
    });

    for (final (description, status) in [
      ('with a status from the subscription', subscriptionStatus),
      ('with a refund lock', creditsStatus.copyWith(refundLocked: true)),
    ]) {
      purchaseReportTest('$description is not reported', (app) {
        app
          ..status = status
          ..start(customer: app.subscribed())
          ..elapse(const Duration(minutes: 2));

        expect(app.reports, isEmpty);
        expect(app.progress, _none);
      });
    }

    purchaseReportTest('is not reported before the status is known', (app) {
      app
        ..answerSync = unavailable
        ..start(customer: app.subscribed())
        ..elapse(const Duration(minutes: 1));
      expect(app.gateway.customerId, isNotNull);
      expect(app.reports, isEmpty);

      app
        ..answerSync = null
        ..synchronize();

      expect(app.reports, hasLength(1));
    });

    purchaseReportTest('is not reported once its end has passed', (app) {
      app
        ..status = subscriptionStatus
        ..start(
          customer: CustomerSubscription(
            requestedAt: app.clock.now(),
            subscriptions: [
              StoreSubscription(
                store: SubscriptionStore.appStore,
                endsAt: app.clock.now().add(const Duration(minutes: 1)),
              ),
            ],
          ),
        )
        ..elapse(const Duration(minutes: 2))
        ..status = creditsStatus
        ..synchronize();

      expect(app.reports, isEmpty);
    });
  });
}
