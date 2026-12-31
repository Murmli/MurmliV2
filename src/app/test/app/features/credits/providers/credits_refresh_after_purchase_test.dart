import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../core/purchases/report/purchase_report_test_setup.dart';

void main() {
  purchaseReportTest('every confirmed purchase fetches the credits '
      'once', (app) {
    app
      ..start()
      ..status = subscriptionStatus
      ..purchase()
      ..elapse(const Duration(minutes: 1));
    expect(app.creditRequestCount, 1);

    app
      ..purchase()
      ..elapse(const Duration(minutes: 1));
    expect(app.creditRequestCount, 2);
  });

  purchaseReportTest('a wait that ends without a confirmation does not fetch '
      'the credits', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(const Duration(milliseconds: 100));
    app.gateway.report(app.unsubscribed());
    app.elapse(const Duration(minutes: 1));

    expect(app.creditRequestCount, 0);
  });
}
