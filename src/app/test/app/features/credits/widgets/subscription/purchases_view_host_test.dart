import 'dart:async';

import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/report/purchase_reporter_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';

import '../../../../../helpers/authentication.dart';
import 'subscription_test_setup.dart';

void main() {
  testWidgets('a purchase that completes after a change of the account is not '
      'reported for the next one', (tester) async {
    final requests = <String>[];
    var apiAccountId = accountId;
    final app = SubscriptionPageApp(tester, usesRealReporter: true);
    await app.open(
      const PaywallRoute(),
      respondFromApi: (request) async {
        requests.add('${request.method} ${request.uri.path}');
        return jsonResponse({'id': apiAccountId});
      },
    );
    final view = tester.widget<PaywallView>(find.byType(PaywallView));
    app.container.listen(purchaseReporterProvider, (_, _) {});

    final session = app.container.read(signedInAccountProvider.notifier);
    unawaited(session.signOut());
    await tester.pumpAndSettle();
    apiAccountId = 'b';
    unawaited(
      session.signInWithEmail(email: signInEmail, password: signInPassword),
    );
    await tester.pumpAndSettle();
    expect(app.container.read(signedInAccountProvider)?.id, 'b');

    view.onPurchaseCompleted!(
      customerInfo(subscriptions: {'product': runningSubscription}),
      storeTransaction,
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      app.container.read(purchaseReporterProvider),
      PurchaseReportProgress.none,
    );
    expect(requests, isNot(contains('POST /v1/users/me/purchases')));
  });
}
