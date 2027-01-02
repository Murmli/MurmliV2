import 'package:dart_mappable/dart_mappable.dart';

import 'customer_subscription.dart';
import 'subscription_store.dart';

part 'subscription_continuation.mapper.dart';

const _longestRenewalDelay = Duration(days: 60);

/// Whether the person would go on paying without cancelling. Only for display,
/// rights never follow from it.
@MappableClass()
sealed class SubscriptionContinuation with SubscriptionContinuationMappable {
  const SubscriptionContinuation();
}

@MappableClass()
final class NoContinuation extends SubscriptionContinuation
    with NoContinuationMappable {
  const NoContinuation();
}

@MappableClass()
final class RenewingContinuation extends SubscriptionContinuation
    with RenewingContinuationMappable {
  const RenewingContinuation(this.stores);

  /// Never empty and never with [SubscriptionStore.other].
  final Set<SubscriptionStore> stores;

  /// Leaves out the purchase data, because states can end up in logs.
  @override
  String toString() => 'RenewingContinuation';
}

/// Cancelled, but still running.
@MappableClass()
final class EndingContinuation extends SubscriptionContinuation
    with EndingContinuationMappable {
  const EndingContinuation();
}

@MappableClass()
final class UnknownContinuation extends SubscriptionContinuation
    with UnknownContinuationMappable {
  const UnknownContinuation();
}

/// Without a fresh read, [lastFromServer] can have missed a purchase or a
/// cancellation since.
SubscriptionContinuation subscriptionContinuationOf(
  CustomerSubscription? lastFromServer, {
  required bool isFreshlyRead,
  required DateTime now,
}) {
  final subscriptions = lastFromServer?.subscriptions ?? const [];
  final renewingStores = {
    for (final subscription in subscriptions)
      if (_isRenewing(subscription, now)) subscription.store,
  };
  final knownRenewingStores = renewingStores.difference({
    SubscriptionStore.other,
  });
  if (knownRenewingStores.isNotEmpty) {
    return RenewingContinuation(knownRenewingStores);
  }
  if (!isFreshlyRead ||
      renewingStores.isNotEmpty ||
      subscriptions.any(
        (subscription) => _isContradictory(subscription, now),
      )) {
    return const UnknownContinuation();
  }
  return subscriptions.any(
        (subscription) =>
            subscription.isCancelled && subscription.endsAt.isAfter(now),
      )
      ? const EndingContinuation()
      : const NoContinuation();
}

/// RevenueCat does not say whether a paused subscription also counts as
/// cancelled, so the pause decides.
bool _isRenewing(StoreSubscription subscription, DateTime now) =>
    (subscription.resumesAt?.isAfter(now) ?? false) ||
    (!subscription.isCancelled && _mayStillRenew(subscription, now));

bool _isContradictory(StoreSubscription subscription, DateTime now) =>
    subscription.isCancelled &&
    subscription.hasBillingIssue &&
    _mayStillRenew(subscription, now);

/// The stores retry a failed payment for up to 60 days, and a renewal can be
/// reported late.
bool _mayStillRenew(StoreSubscription subscription, DateTime now) => [
  subscription.endsAt,
  ?subscription.resumesAt,
  ?subscription.billingIssueDetectedAt,
].any((start) => !now.isAfter(start.add(_longestRenewalDelay)));
