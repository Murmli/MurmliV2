import '../../../../../i18n/strings.g.dart';
import '../../../../core/account_status/account_status.dart';
import '../../../../core/purchases/report/purchase_report_progress.dart';
import '../../models/restriction/account_restriction_of.dart';
import '../../views/account_restriction_texts.dart';

bool isPurchaseWaiting(PurchaseReportProgress progress) =>
    progress != PurchaseReportProgress.none;

({String message, String actionLabel}) accountRestrictionContent(
  Translations translations,
  AccountStatus? status,
  PurchaseReportProgress progress,
) {
  final texts = translations.accountRestriction;
  return (
    message: accountRestrictionMessage(
      translations,
      accountRestrictionOf(status, progress),
    ),
    actionLabel: isPurchaseWaiting(progress)
        ? texts.toPurchase
        : texts.toSubscription,
  );
}
