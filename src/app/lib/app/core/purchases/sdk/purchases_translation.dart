import 'package:purchases_flutter/purchases_flutter.dart';

import '../subscription/customer_subscription.dart';
import '../subscription/subscription_store.dart';
import 'purchases_failure.dart';

PurchasesFailure purchasesFailureOf(PurchasesErrorCode code) =>
    PurchasesFailure(code.name);

/// Throws a [PurchasesFailure] when the SDK delivers an unreadable date, whose
/// own error would quote it.
CustomerSubscription customerSubscriptionOf(CustomerInfo customerInfo) =>
    CustomerSubscription(
      requestedAt: _dateOf(customerInfo.requestDate),
      subscriptions: [
        for (final subscription
            in customerInfo.subscriptionsByProductIdentifier.values)
          ?_storeSubscriptionOf(subscription),
      ],
      isFromDeviceStore:
          customerInfo.entitlements.verification ==
          VerificationResult.verifiedOnDevice,
    );

StoreSubscription? _storeSubscriptionOf(SubscriptionInfo subscription) {
  final expiresAt = _optionalDateOf(subscription.expiresDate);
  if (expiresAt == null) {
    return null;
  }
  final gracePeriodExpiresAt = _optionalDateOf(
    subscription.gracePeriodExpiresDate,
  );
  return StoreSubscription(
    store: _storeOf(subscription.store),
    endsAt:
        gracePeriodExpiresAt != null && gracePeriodExpiresAt.isAfter(expiresAt)
        ? gracePeriodExpiresAt
        : expiresAt,
    isCancelled: subscription.unsubscribeDetectedAt != null,
    billingIssueDetectedAt: _optionalDateOf(
      subscription.billingIssuesDetectedAt,
    ),
    resumesAt: _optionalDateOf(subscription.autoResumeDate),
  );
}

SubscriptionStore _storeOf(Store store) => switch (store) {
  Store.appStore || Store.macAppStore => SubscriptionStore.appStore,
  Store.playStore => SubscriptionStore.googlePlay,
  _ => SubscriptionStore.other,
};

DateTime? _optionalDateOf(String? date) => date == null ? null : _dateOf(date);

DateTime _dateOf(String date) =>
    DateTime.tryParse(date) ??
    (throw purchasesFailureOf(PurchasesErrorCode.customerInfoError));
