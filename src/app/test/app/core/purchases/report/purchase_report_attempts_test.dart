import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../features/credits/credits_test_setup.dart' show unavailable;
import 'purchase_report_test_setup.dart';

const _none = PurchaseReportProgress.none;
const _waiting = PurchaseReportProgress.waiting;
const _takesLonger = PurchaseReportProgress.takesLonger;

void main() {
  purchaseReportTest('six accepted reports without a confirmation take longer, '
      'then only occasions report again', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(const Duration(seconds: 20));
    expect(app.progress, _waiting);
    app.elapse(allAttempts);
    expect(app.reports, hasLength(6));
    expect(app.progress, _takesLonger);
    final acceptedAt = app.storedReports().single.acceptedAt;

    app.elapse(const Duration(hours: 1));
    expect(app.reports, hasLength(6));

    app.returnToForeground();
    expect(app.reports, hasLength(7));
    app
      ..setNetwork(isAvailable: false)
      ..setNetwork(isAvailable: true);
    expect(app.reports, hasLength(8));
    app
      ..reporter.reportNow()
      ..elapse(const Duration(hours: 1));
    expect(app.reports, hasLength(9));
    expect(app.progress, _takesLonger);
    expect(app.storedReports().single.acceptedAt, acceptedAt);
  });

  for (final (description, answer, duration) in [
    ('502', problem(502, 'store-unavailable'), allAttempts),
    ('503', unavailable, allAttempts),
    ('no answer', leaveUnanswered, const Duration(minutes: 7)),
    ('429 without a time to wait', problem(429, 'rate-limited'), allAttempts),
  ]) {
    purchaseReportTest('$description counts as an attempt and shows no error '
        'dialog', (app) {
      app
        ..start()
        ..answerPurchase = answer
        ..purchase()
        ..elapse(duration);

      expect(app.reports, hasLength(6));
      expect(app.progress, _takesLonger);
      expect(app.container.read(failedApiRequestTraceIdProvider), isNull);
    });
  }

  purchaseReportTest('an occasion brings the next attempt forward without '
      'more attempts', (app) {
    app
      ..start()
      ..answerPurchase = unavailable
      ..purchase()
      ..elapse(const Duration(milliseconds: 100));
    expect(app.reports, hasLength(1));

    app.returnToForeground();
    expect(app.reports, hasLength(2));

    app.elapse(const Duration(minutes: 5));
    expect(app.reports, hasLength(6));
  });

  purchaseReportTest('an occasion during an unanswered attempt follows it '
      'instead of sending a second one', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(allAttempts)
      ..answerPurchase = leaveUnanswered
      ..requests.clear()
      ..returnToForeground()
      ..returnToForeground();
    expect(app.reports, hasLength(1));

    app
      ..answerPurchase = accept
      ..elapse(const Duration(minutes: 5));

    expect(app.reports, hasLength(2));
  });

  purchaseReportTest('no occasion reports before the wait of the server has '
      'ended, then the attempts go on', (app) {
    app
      ..start()
      ..answerPurchase = problem(429, 'rate-limited', retryAfterSeconds: 30)
      ..purchase()
      ..elapse(const Duration(seconds: 1))
      ..answerPurchase = accept
      ..returnToForeground()
      ..setNetwork(isAvailable: false)
      ..setNetwork(isAvailable: true)
      ..elapse(const Duration(seconds: 28));
    expect(app.reports, hasLength(1));

    app
      ..status = subscriptionStatus
      ..elapse(const Duration(seconds: 2));

    expect(app.reports, hasLength(2));
    expect(app.progress, _none);
  });

  purchaseReportTest('a wait of the server for the last attempt takes '
      'longer', (app) {
    app
      ..start()
      ..answerPurchase = unavailable
      ..purchase()
      ..elapse(const Duration(seconds: 20));
    expect(app.reports, hasLength(5));

    app
      ..answerPurchase = problem(429, 'rate-limited', retryAfterSeconds: 30)
      ..elapse(const Duration(minutes: 10));

    expect(app.reports, hasLength(6));
    expect(app.progress, _takesLonger);
  });

  purchaseReportTest('occasions during a wait of the server after the last '
      'attempt cause exactly one attempt once it has ended', (app) {
    app
      ..start()
      ..answerPurchase = unavailable
      ..purchase()
      ..elapse(const Duration(seconds: 20))
      ..answerPurchase = problem(429, 'rate-limited', retryAfterSeconds: 300)
      ..elapse(const Duration(seconds: 20));
    expect(app.reports, hasLength(6));

    app
      ..answerPurchase = unavailable
      ..returnToForeground()
      ..setNetwork(isAvailable: false)
      ..setNetwork(isAvailable: true)
      ..elapse(const Duration(minutes: 4));
    expect(app.reports, hasLength(6));
    expect(app.progress, _takesLonger);

    app.elapse(const Duration(minutes: 1));
    expect(app.reports, hasLength(7));

    app.elapse(const Duration(hours: 1));
    expect(app.reports, hasLength(7));
  });

  purchaseReportTest('only the change to a status from the subscription is an '
      'occasion, not every further sync with it', (app) {
    app
      ..start()
      ..answerPurchase = unavailable
      ..purchase()
      ..elapse(allAttempts)
      ..requests.clear()
      ..status = subscriptionStatus
      ..synchronize();
    expect(app.reports, hasLength(1));

    app
      ..synchronize()
      ..synchronize();

    expect(app.reports, hasLength(1));
  });

  purchaseReportTest('a purchase without a network is reported and confirmed '
      'after a restart with the network', (app) {
    app
      ..start()
      ..setNetwork(isAvailable: false)
      ..purchase()
      ..elapse(const Duration(seconds: 1))
      ..stop()
      ..start();
    expect(app.progress, _waiting);
    expect(app.creditRequestCount, 0);

    app
      ..requests.clear()
      ..status = subscriptionStatus
      ..setNetwork(isAvailable: true)
      ..elapse(const Duration(seconds: 1));

    expect(app.reports, hasLength(1));
    expect(app.progress, _none);
    expect(app.storedReports(), isEmpty);
  });

  purchaseReportTest('a restart attempts up to six times again, but once when '
      'it already takes longer', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(const Duration(seconds: 1))
      ..stop()
      ..start()
      ..elapse(allAttempts);
    expect(app.reports, hasLength(6));

    app
      ..stop()
      ..start();
    expect(app.progress, _takesLonger);
    app.elapse(const Duration(hours: 1));
    expect(app.reports, hasLength(1));
  });

  purchaseReportTest('an account that is gone ends the session through the '
      'sync', (app) {
    app
      ..start()
      ..answerPurchase = problem(410, 'account-gone')
      ..answerSync = problem(410, 'account-gone')
      ..purchase()
      ..elapse(const Duration(milliseconds: 100));

    expect(app.container.read(signedInAccountProvider), isNull);
    app.elapse(const Duration(minutes: 5));
    expect(app.reports, hasLength(1));
    expect(app.progress, _none);
  });
}
