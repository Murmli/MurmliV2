import 'package:dart_mappable/dart_mappable.dart';

import 'credit_booking.dart';
import 'credits_failure_reason.dart';

part 'credit_history_state.mapper.dart';

@MappableClass()
sealed class CreditHistoryState with CreditHistoryStateMappable {
  const CreditHistoryState();
}

@MappableClass()
final class CreditHistoryLoading extends CreditHistoryState
    with CreditHistoryLoadingMappable {
  const CreditHistoryLoading();
}

/// The first page could not be loaded.
@MappableClass()
final class CreditHistoryFailed extends CreditHistoryState
    with CreditHistoryFailedMappable {
  const CreditHistoryFailed(this.reason);

  final CreditsFailureReason reason;
}

@MappableClass()
final class CreditHistoryLoaded extends CreditHistoryState
    with CreditHistoryLoadedMappable {
  const CreditHistoryLoaded({
    required this.bookings,
    required this.olderBookings,
  });

  /// Newest first.
  final List<CreditBooking> bookings;
  final OlderCreditBookings olderBookings;
}

/// What is known about the page after the loaded ones.
@MappableEnum()
enum OlderCreditBookings { none, available, loading, failed }
