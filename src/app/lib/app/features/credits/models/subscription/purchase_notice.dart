import 'package:dart_mappable/dart_mappable.dart';

import '../../../../core/purchases/sdk/purchases_failure.dart';

part 'purchase_notice.mapper.dart';

/// What the app explains after a failed purchase or restore, in addition to
/// the dialog of the SDK.
@MappableEnum()
enum PurchaseNotice { otherAccount, alreadyPurchased }

PurchaseNotice? purchaseNoticeOf(
  PurchasesFailure failure, {
  required bool isRestore,
}) => switch (failure.code) {
  'receiptAlreadyInUseError' ||
  'receiptInUseByOtherSubscriberError' => PurchaseNotice.otherAccount,
  'productAlreadyPurchasedError' when !isRestore =>
    PurchaseNotice.alreadyPurchased,
  _ => null,
};
