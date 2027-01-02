import '../../../../core/purchases/report/purchase_report_progress.dart';
import '../../../../core/purchases/subscription/purchases_account_state.dart';
import '../../../../core/purchases/subscription/subscription_status.dart';
import 'subscription_card_state.dart';

/// Not next to [SubscriptionCardState], because views must not reach the core.
SubscriptionCardState subscriptionCardStateOf(
  PurchasesAccountState account,
  PurchaseReportProgress progress,
) => switch ((progress, account.subscription)) {
  (PurchaseReportProgress.takesLonger, _) =>
    const SubscriptionCardTakesLonger(),
  (PurchaseReportProgress.waiting, _) => const SubscriptionCardConfirming(),
  (PurchaseReportProgress.none, SubscriptionLoading()) =>
    const SubscriptionCardLoading(),
  (PurchaseReportProgress.none, SubscriptionUnavailable()) =>
    const SubscriptionCardUnavailable(),
  (PurchaseReportProgress.none, _) when !account.isSdkUsable =>
    const SubscriptionCardUnavailable(),
  (
    PurchaseReportProgress.none,
    RunningSubscription(:final isCancelled, :final endsOrRenewsAt),
  ) =>
    SubscriptionCardRunning(
      isCancelled: isCancelled,
      endsOrRenewsAt: endsOrRenewsAt,
    ),
  (PurchaseReportProgress.none, NoSubscription()) =>
    const SubscriptionCardNone(),
};
