import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/features/credits/models/restriction/account_restriction.dart';
import 'package:app/app/features/credits/models/restriction/account_restriction_of.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/account_statuses.dart';

void main() {
  const waitingProgresses = [
    PurchaseReportProgress.waiting,
    PurchaseReportProgress.takesLonger,
  ];

  AccountStatus withReason(String reason, {bool refundLocked = false}) =>
      creditsStatus.copyWith(reason: reason, refundLocked: refundLocked);

  test('a refund lock comes before every reason and a waiting purchase', () {
    for (final reason in ['none', 'credits', 'subscription', 'somethingNew']) {
      for (final progress in PurchaseReportProgress.values) {
        expect(
          accountRestrictionOf(
            withReason(reason, refundLocked: true),
            progress,
          ),
          AccountRestriction.refundLocked,
          reason: '$reason, $progress',
        );
      }
    }
  });

  test('a waiting purchase comes before the reason', () {
    for (final status in [withReason('none'), withReason('credits'), null]) {
      for (final progress in waitingProgresses) {
        expect(
          accountRestrictionOf(status, progress),
          AccountRestriction.purchaseConfirming,
          reason: '$status, $progress',
        );
      }
    }
  });

  for (final (description, status, expected) in [
    ('"none"', withReason('none'), AccountRestriction.withoutSubscription),
    ('"credits"', withReason('credits'), AccountRestriction.withCredits),
    ('"subscription"', withReason('subscription'), AccountRestriction.general),
    ('an unknown one', withReason('somethingNew'), AccountRestriction.general),
    ('no known status', null, AccountRestriction.general),
  ]) {
    test('without lock and purchase the reason decides: $description', () {
      expect(
        accountRestrictionOf(status, PurchaseReportProgress.none),
        expected,
      );
    });
  }
}
