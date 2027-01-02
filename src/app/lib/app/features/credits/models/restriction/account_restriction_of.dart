import '../../../../core/account_status/account_status.dart';
import '../../../../core/purchases/report/purchase_report_progress.dart';
import 'account_restriction.dart';

/// Not next to [AccountRestriction], because views must not reach the core.
AccountRestriction accountRestrictionOf(
  AccountStatus? status,
  PurchaseReportProgress progress,
) => switch ((status, progress)) {
  (AccountStatus(refundLocked: true), _) => AccountRestriction.refundLocked,
  (_, PurchaseReportProgress.waiting || PurchaseReportProgress.takesLonger) =>
    AccountRestriction.purchaseConfirming,
  (AccountStatus(reason: 'none'), _) => AccountRestriction.withoutSubscription,
  (AccountStatus(reason: 'credits'), _) => AccountRestriction.withCredits,
  _ => AccountRestriction.general,
};
