import 'package:dart_mappable/dart_mappable.dart';

part 'subscription_status.mapper.dart';

/// Only for display, rights never follow from it. The texts of these classes
/// leave out the purchase data, because states can end up in logs.
@MappableClass()
sealed class SubscriptionStatus with SubscriptionStatusMappable {
  const SubscriptionStatus();
}

@MappableClass()
final class SubscriptionLoading extends SubscriptionStatus
    with SubscriptionLoadingMappable {
  const SubscriptionLoading();
}

@MappableClass()
final class SubscriptionUnavailable extends SubscriptionStatus
    with SubscriptionUnavailableMappable {
  const SubscriptionUnavailable();
}

@MappableClass()
final class NoSubscription extends SubscriptionStatus
    with NoSubscriptionMappable {
  const NoSubscription({required this.requestedAt});

  /// When RevenueCat delivered this, by its clock.
  final DateTime requestedAt;

  @override
  String toString() => 'NoSubscription';
}

@MappableClass()
final class RunningSubscription extends SubscriptionStatus
    with RunningSubscriptionMappable {
  const RunningSubscription({
    required this.requestedAt,
    required this.isCancelled,
    required this.endsOrRenewsAt,
  });

  /// When RevenueCat delivered this, by its clock.
  final DateTime requestedAt;
  final bool isCancelled;

  /// The end when [isCancelled], otherwise the renewal. `null` when a failed
  /// payment leaves the renewal open.
  final DateTime? endsOrRenewsAt;

  @override
  String toString() => 'RunningSubscription';
}
