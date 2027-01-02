import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../features/credits/credits_test_setup.dart' show unavailable;
import 'purchase_report_test_setup.dart';

const _none = PurchaseReportProgress.none;
const _waiting = PurchaseReportProgress.waiting;

void main() {
  purchaseReportTest('nothing of an open report reaches the next '
      'account', (app) {
    app
      ..start()
      ..answerPurchase = unavailable
      ..purchase()
      ..elapse(const Duration(milliseconds: 100))
      ..signOut();
    expect(app.progress, _none);

    app
      ..requests.clear()
      ..signInAs('b')
      ..elapse(const Duration(minutes: 5));

    expect(app.reports, isEmpty);
    expect(app.progress, _none);
    expect(app.storedReports(), isEmpty);
  });

  purchaseReportTest('an answer that arrives after a change of the account '
      'counts for nobody', (app) {
    app
      ..start()
      ..answerPurchase = ((request) async {
        await Future<void>.delayed(const Duration(seconds: 5));
        return accept(request);
      })
      ..purchase()
      ..elapse(const Duration(seconds: 1))
      ..signOut()
      ..status = subscriptionStatus
      ..signInAs('b')
      ..elapse(const Duration(minutes: 1));

    expect(app.reports, hasLength(1));
    expect(app.progress, _none);
    expect(app.creditRequestCount, 0);
    expect(app.storedReports(), isEmpty);
  });

  purchaseReportTest('a purchase right after the sign-in is stored once the '
      'local data belongs to the account', (app) {
    app
      ..start()
      ..signOut()
      ..answerPurchase = unavailable
      ..container.listen(signedInAccountProvider, (_, _) => app.purchase())
      ..signInAs('b')
      ..elapse(const Duration(milliseconds: 100))
      ..stop()
      ..start();

    expect(app.progress, _waiting);
    expect(app.storedReports(), hasLength(1));
  });

  purchaseReportTest('a second purchase during a report is reported after '
      'it', (app) {
    var openRequestCount = 0;
    var highestOpenRequestCount = 0;
    Future<ResponseBody> acceptSlowly(RequestOptions request) async {
      openRequestCount++;
      if (openRequestCount > highestOpenRequestCount) {
        highestOpenRequestCount = openRequestCount;
      }
      await Future<void>.delayed(const Duration(seconds: 5));
      openRequestCount--;
      return accept(request);
    }

    app
      ..start()
      ..answerPurchase = acceptSlowly
      ..purchase()
      ..elapse(const Duration(seconds: 1))
      ..purchase()
      ..elapse(const Duration(seconds: 5));
    expect(app.reports, hasLength(2));
    expect(app.storedReports().single.acceptedAt, isNull);

    app.elapse(const Duration(seconds: 5));
    expect(app.storedReports().single.acceptedAt, isNotNull);
    expect(highestOpenRequestCount, 1);
  });

  purchaseReportTest('neither the log nor the text of the state names the '
      'purchase', (app) {
    app
      ..start()
      ..answerPurchase = unavailable
      ..purchase()
      ..elapse(allAttempts);

    expect(app.reports, isNotEmpty);
    expect(app.log(), isNot(contains('2031')));
    expect(
      app.log(),
      isNot(contains('${app.storedReports().single.customerInfoRequestedAt}')),
    );
    expect(app.log(), isNot(contains('PurchaseReport')));
  });
}
