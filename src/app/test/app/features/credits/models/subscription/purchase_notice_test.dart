import 'package:app/app/core/purchases/sdk/purchases_translation.dart';
import 'package:app/app/features/credits/models/subscription/purchase_notice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

void main() {
  Map<PurchasesErrorCode, PurchaseNotice> notices({
    required bool isRestore,
  }) => {
    for (final code in PurchasesErrorCode.values)
      code: ?purchaseNoticeOf(purchasesFailureOf(code), isRestore: isRestore),
  };

  test('a failed purchase explains only a subscription of another account and '
      'one the store account already has', () {
    expect(notices(isRestore: false), {
      PurchasesErrorCode.receiptAlreadyInUseError: PurchaseNotice.otherAccount,
      PurchasesErrorCode.receiptInUseByOtherSubscriberError:
          PurchaseNotice.otherAccount,
      PurchasesErrorCode.productAlreadyPurchasedError:
          PurchaseNotice.alreadyPurchased,
    });
  });

  test('a failed restore explains only a subscription of another account', () {
    expect(notices(isRestore: true), {
      PurchasesErrorCode.receiptAlreadyInUseError: PurchaseNotice.otherAccount,
      PurchasesErrorCode.receiptInUseByOtherSubscriberError:
          PurchaseNotice.otherAccount,
    });
  });
}
