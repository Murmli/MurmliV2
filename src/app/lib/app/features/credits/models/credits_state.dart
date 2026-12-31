import 'package:dart_mappable/dart_mappable.dart';

import 'credit_snapshot.dart';
import 'credits_failure_reason.dart';

part 'credits_state.mapper.dart';

/// A running request never changes the state, only its result does.
@MappableClass()
sealed class CreditsState with CreditsStateMappable {
  const CreditsState();
}

/// The device has not been asked for a stored snapshot yet, or nobody is
/// signed in.
@MappableClass()
final class CreditsUnread extends CreditsState with CreditsUnreadMappable {
  const CreditsUnread();
}

/// The device has no snapshot and the first request has no result yet.
@MappableClass()
final class CreditsLoading extends CreditsState with CreditsLoadingMappable {
  const CreditsLoading();
}

/// There has never been a snapshot and the last request failed.
@MappableClass()
final class CreditsUnavailable extends CreditsState
    with CreditsUnavailableMappable {
  const CreditsUnavailable(this.reason);

  final CreditsFailureReason reason;
}

@MappableClass()
final class CreditsAvailable extends CreditsState
    with CreditsAvailableMappable {
  const CreditsAvailable(this.snapshot, {this.mayBeOutdated = false});

  final CreditSnapshot snapshot;

  /// Whether the last request failed.
  final bool mayBeOutdated;
}
