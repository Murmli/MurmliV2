import 'package:purchases_flutter/purchases_flutter.dart';

import '../subscription/customer_subscription.dart';
import 'purchases_failure.dart';

PurchasesFailure purchasesFailureOf(PurchasesErrorCode code) =>
    PurchasesFailure(code.name);

/// Throws a [PurchasesFailure] when the SDK delivers an unreadable date, whose
/// own error would quote it.
CustomerSubscription customerSubscriptionOf(CustomerInfo customerInfo) {
  LatestSubscription? latest;
  for (final subscription
      in customerInfo.subscriptionsByProductIdentifier.values) {
    final candidate = _latestSubscriptionOf(subscription);
    if (candidate != null &&
        (latest == null || candidate.endsAt.isAfter(latest.endsAt))) {
      latest = candidate;
    }
  }
  return CustomerSubscription(
    requestedAt: _dateOf(customerInfo.requestDate),
    latest: latest,
  );
}

LatestSubscription? _latestSubscriptionOf(SubscriptionInfo subscription) {
  final expiresDate = subscription.expiresDate;
  if (expiresDate == null) {
    return null;
  }
  final expiresAt = _dateOf(expiresDate);
  final gracePeriodExpiresDate = subscription.gracePeriodExpiresDate;
  final gracePeriodExpiresAt = gracePeriodExpiresDate == null
      ? expiresAt
      : _dateOf(gracePeriodExpiresDate);
  return LatestSubscription(
    endsAt: gracePeriodExpiresAt.isAfter(expiresAt)
        ? gracePeriodExpiresAt
        : expiresAt,
    isCancelled: subscription.unsubscribeDetectedAt != null,
    hasBillingIssue: subscription.billingIssuesDetectedAt != null,
  );
}

DateTime _dateOf(String date) =>
    DateTime.tryParse(date) ??
    (throw purchasesFailureOf(PurchasesErrorCode.customerInfoError));
