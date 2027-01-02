import 'package:dart_mappable/dart_mappable.dart';

part 'subscription_card_state.mapper.dart';

@MappableClass()
sealed class SubscriptionCardState with SubscriptionCardStateMappable {
  const SubscriptionCardState();
}

/// The store has completed a purchase that the backend has not confirmed after
/// all attempts.
@MappableClass()
final class SubscriptionCardTakesLonger extends SubscriptionCardState
    with SubscriptionCardTakesLongerMappable {
  const SubscriptionCardTakesLonger();
}

@MappableClass()
final class SubscriptionCardConfirming extends SubscriptionCardState
    with SubscriptionCardConfirmingMappable {
  const SubscriptionCardConfirming();
}

@MappableClass()
final class SubscriptionCardUnavailable extends SubscriptionCardState
    with SubscriptionCardUnavailableMappable {
  const SubscriptionCardUnavailable();
}

@MappableClass()
final class SubscriptionCardLoading extends SubscriptionCardState
    with SubscriptionCardLoadingMappable {
  const SubscriptionCardLoading();
}

@MappableClass()
final class SubscriptionCardRunning extends SubscriptionCardState
    with SubscriptionCardRunningMappable {
  const SubscriptionCardRunning({
    required this.isCancelled,
    required this.endsOrRenewsAt,
  });

  final bool isCancelled;

  /// The end when [isCancelled], otherwise the renewal. `null` when a failed
  /// payment leaves the renewal open.
  final DateTime? endsOrRenewsAt;

  /// Leaves out the purchase data, because states can end up in logs.
  @override
  String toString() => 'SubscriptionCardRunning';
}

@MappableClass()
final class SubscriptionCardNone extends SubscriptionCardState
    with SubscriptionCardNoneMappable {
  const SubscriptionCardNone();
}
