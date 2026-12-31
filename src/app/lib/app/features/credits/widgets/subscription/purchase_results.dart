import 'package:talker/talker.dart';

import '../../../../core/purchases/report/purchase_reporter_provider.dart';
import '../../../../core/purchases/sdk/purchases_failure.dart';
import '../../../../core/purchases/subscription/customer_subscription.dart';
import '../../models/subscription/purchase_notice.dart';

/// Takes the results of one opened view of the SDK. Independent of its page,
/// because a purchase can complete after the page is closed.
class PurchaseResults {
  PurchaseResults(this._reporter, this._talker);

  final PurchaseReporter _reporter;
  final Talker _talker;

  /// What to explain about the last purchase or restore.
  PurchaseNotice? get notice => _notice;
  PurchaseNotice? _notice;

  void complete(CustomerSubscription Function() readCustomer) {
    _notice = null;
    try {
      _reporter.reportCompleted(readCustomer());
    } on PurchasesFailure catch (failure) {
      _log('result', failure);
    }
  }

  void cancel() => _notice = null;

  void fail(PurchasesFailure failure, {required bool isRestore}) {
    _notice = purchaseNoticeOf(failure, isRestore: isRestore);
    _log(isRestore ? 'restore' : 'purchase', failure);
  }

  void _log(String step, PurchasesFailure failure) =>
      _talker.warning('Purchases $step failed: ${failure.code}');
}
