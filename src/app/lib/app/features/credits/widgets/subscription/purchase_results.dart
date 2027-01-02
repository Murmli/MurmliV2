import 'package:talker/talker.dart';

import '../../../../core/authentication/account.dart';
import '../../../../core/purchases/report/purchase_reporter_provider.dart';
import '../../../../core/purchases/sdk/log_purchases_failure.dart';
import '../../../../core/purchases/sdk/purchases_failure.dart';
import '../../../../core/purchases/subscription/customer_subscription.dart';
import '../../models/subscription/purchase_notice.dart';

/// Takes the results of one opened view of the SDK. Independent of its page,
/// because a purchase can complete after the page is closed. Its results belong
/// to the account that opened the page.
class PurchaseResults {
  PurchaseResults(this._account, this._reporter, this._talker);

  final Account? _account;
  final PurchaseReporter _reporter;
  final Talker _talker;

  PurchaseNotice? get notice => _notice;
  PurchaseNotice? _notice;

  void complete(CustomerSubscription Function() readCustomer) {
    _notice = null;
    try {
      _reporter.reportCompleted(readCustomer(), account: _account);
    } on PurchasesFailure catch (failure) {
      warnOfPurchasesFailure(_talker, 'result', failure);
    }
  }

  void cancel() => _notice = null;

  void fail(PurchasesFailure failure, {required bool isRestore}) {
    _notice = purchaseNoticeOf(failure, isRestore: isRestore);
    warnOfPurchasesFailure(
      _talker,
      isRestore ? 'restore' : 'purchase',
      failure,
    );
  }
}
