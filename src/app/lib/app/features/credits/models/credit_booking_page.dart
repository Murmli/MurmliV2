import 'package:dart_mappable/dart_mappable.dart';

import 'credit_booking.dart';

part 'credit_booking_page.mapper.dart';

@MappableClass()
class CreditBookingPage with CreditBookingPageMappable {
  const CreditBookingPage({required this.bookings, required this.nextCursor});

  /// Newest first.
  final List<CreditBooking> bookings;

  /// `null` on the last page.
  final String? nextCursor;
}
