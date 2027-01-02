import 'package:dart_mappable/dart_mappable.dart';

import 'subscription_status.dart';
import 'subscription_store.dart';

part 'customer_subscription.mapper.dart';

/// What RevenueCat knew about the subscriptions of a customer at one moment.
@MappableClass()
class CustomerSubscription with CustomerSubscriptionMappable {
  const CustomerSubscription({
    required this.requestedAt,
    this.subscriptions = const [],
    this.isFromDeviceStore = false,
  });

  /// By the clock of RevenueCat, or of the device when [isFromDeviceStore].
  final DateTime requestedAt;

  /// Only those with an end, also ended ones.
  final List<StoreSubscription> subscriptions;

  /// Whether the SDK could not reach RevenueCat and worked this out from the
  /// store of the device alone, which does not know the other store.
  final bool isFromDeviceStore;

  /// `null` when the last known end has passed since [requestedAt]: the
  /// subscription may have been renewed, only newer data can tell.
  SubscriptionStatus? statusAt(DateTime now) {
    final latest = _latest;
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

  StoreSubscription? get _latest => subscriptions.isEmpty
      ? null
      : subscriptions.reduce(
          (latest, candidate) =>
              candidate.endsAt.isAfter(latest.endsAt) ? candidate : latest,
        );

  /// Leaves out the purchase data, because states can end up in logs.
  @override
  String toString() => 'CustomerSubscription';
}

@MappableClass()
class StoreSubscription with StoreSubscriptionMappable {
  const StoreSubscription({
    required this.store,
    required this.endsAt,
    this.isCancelled = false,
    this.billingIssueDetectedAt,
    this.resumesAt,
  });

  final SubscriptionStore store;

  /// Including a grace period after a failed payment.
  final DateTime endsAt;
  final bool isCancelled;
  final DateTime? billingIssueDetectedAt;

  /// The end of a pause, which only Google Play offers.
  final DateTime? resumesAt;

  bool get hasBillingIssue => billingIssueDetectedAt != null;

  @override
  String toString() => 'StoreSubscription';
}
