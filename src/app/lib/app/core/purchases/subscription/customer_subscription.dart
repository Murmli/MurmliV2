import 'package:dart_mappable/dart_mappable.dart';

import 'subscription_status.dart';

part 'customer_subscription.mapper.dart';

/// What RevenueCat knew about the subscription of a customer at one moment.
@MappableClass()
class CustomerSubscription with CustomerSubscriptionMappable {
  const CustomerSubscription({required this.requestedAt, this.latest});

  /// By the clock of RevenueCat.
  final DateTime requestedAt;

  /// `null` when the customer never had a subscription with an end.
  final LatestSubscription? latest;

  /// `null` when the last known end has passed since [requestedAt]: the
  /// subscription may have been renewed, only newer data can tell.
  SubscriptionStatus? statusAt(DateTime now) {
    final latest = this.latest;
    if (latest == null || requestedAt.isAfter(latest.endsAt)) {
      return NoSubscription(requestedAt: requestedAt);
    }
    if (!latest.endsAt.isAfter(now)) {
      return null;
    }
    return RunningSubscription(
      requestedAt: requestedAt,
      isCancelled: latest.isCancelled,
      endsOrRenewsAt: latest.hasBillingIssue && !latest.isCancelled
          ? null
          : latest.endsAt,
    );
  }

  /// Leaves out the purchase data, because states can end up in logs.
  @override
  String toString() => 'CustomerSubscription';
}

/// The subscription of a customer that ends last.
@MappableClass()
class LatestSubscription with LatestSubscriptionMappable {
  const LatestSubscription({
    required this.endsAt,
    this.isCancelled = false,
    this.hasBillingIssue = false,
  });

  /// Including a grace period after a failed payment.
  final DateTime endsAt;
  final bool isCancelled;
  final bool hasBillingIssue;

  @override
  String toString() => 'LatestSubscription';
}
