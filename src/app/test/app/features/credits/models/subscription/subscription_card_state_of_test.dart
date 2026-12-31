import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_state.dart';
import 'package:app/app/core/purchases/subscription/subscription_status.dart';
import 'package:app/app/features/credits/models/subscription/subscription_card_state.dart';
import 'package:app/app/features/credits/models/subscription/subscription_card_state_of.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final requestedAt = DateTime.utc(2026, 12, 10);
  final endsAt = DateTime.utc(2027, 1, 9);
  final noSubscription = NoSubscription(requestedAt: requestedAt);
  RunningSubscription running({
    bool isCancelled = false,
    DateTime? endsOrRenewsAt,
  }) => RunningSubscription(
    requestedAt: requestedAt,
    isCancelled: isCancelled,
    endsOrRenewsAt: endsOrRenewsAt,
  );
  final statuses = [
    const SubscriptionLoading(),
    const SubscriptionUnavailable(),
    noSubscription,
    running(endsOrRenewsAt: endsAt),
    running(isCancelled: true, endsOrRenewsAt: endsAt),
  ];

  SubscriptionCardState stateOf(
    SubscriptionStatus subscription, {
    bool isSdkUsable = true,
    PurchaseReportProgress progress = PurchaseReportProgress.none,
  }) => subscriptionCardStateOf(
    PurchasesAccountState(isSdkUsable: isSdkUsable, subscription: subscription),
    progress,
  );

  for (final (progress, expected) in const [
    (PurchaseReportProgress.takesLonger, SubscriptionCardTakesLonger()),
    (PurchaseReportProgress.waiting, SubscriptionCardConfirming()),
  ]) {
    test('a report that is ${progress.name} goes before every subscription, '
        'with and without a usable SDK', () {
      for (final subscription in statuses) {
        for (final isSdkUsable in [true, false]) {
          expect(
            stateOf(subscription, isSdkUsable: isSdkUsable, progress: progress),
            expected,
            reason: '$subscription, usable: $isSdkUsable',
          );
        }
      }
    });
  }

  test('an unavailable subscription shows as unavailable', () {
    expect(
      stateOf(const SubscriptionUnavailable()),
      const SubscriptionCardUnavailable(),
    );
  });

  test(
    'without a usable SDK only a loading subscription is not unavailable',
    () {
      for (final subscription in statuses) {
        expect(
          stateOf(subscription, isSdkUsable: false),
          subscription is SubscriptionLoading
              ? const SubscriptionCardLoading()
              : const SubscriptionCardUnavailable(),
          reason: '$subscription',
        );
      }
    },
  );

  test('a loading subscription shows as loading', () {
    expect(
      stateOf(const SubscriptionLoading()),
      const SubscriptionCardLoading(),
    );
  });

  test('a cancelled subscription shows its end', () {
    expect(
      stateOf(running(isCancelled: true, endsOrRenewsAt: endsAt)),
      SubscriptionCardRunning(isCancelled: true, endsOrRenewsAt: endsAt),
    );
  });

  test('a running subscription shows its renewal, after a failed payment '
      'none', () {
    for (final renewsAt in [endsAt, null]) {
      expect(
        stateOf(running(endsOrRenewsAt: renewsAt)),
        SubscriptionCardRunning(isCancelled: false, endsOrRenewsAt: renewsAt),
      );
    }
  });

  test('no subscription shows as none', () {
    expect(stateOf(noSubscription), const SubscriptionCardNone());
  });

  test('the text of a running subscription leaves out its data', () {
    expect(
      stateOf(running(endsOrRenewsAt: endsAt)).toString(),
      'SubscriptionCardRunning',
    );
  });
}
