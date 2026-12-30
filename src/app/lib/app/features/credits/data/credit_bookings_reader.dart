import '../models/credit_action_kind.dart';
import '../models/credit_booking.dart';
import '../models/credit_booking_page.dart';
import 'answer_values.dart';

/// The body of an answer of `GET /v1/credits/bookings`, `null` when any part
/// of it is unreadable: nobody would notice a missing booking.
CreditBookingPage? readCreditBookings(Object? body) {
  if (body case {
    'bookings': final List<Object?> bookingValues,
    'nextCursor': final String? nextCursor,
  }) {
    final bookings = readAll(bookingValues, _readBooking);
    return bookings == null
        ? null
        : CreditBookingPage(bookings: bookings, nextCursor: nextCursor);
  }
  return null;
}

CreditBooking? _readBooking(Object? booking) {
  if (booking case {
    'kind': final String kind,
    'cause': final String? cause,
    'actionKind': final String? actionKind,
    'amount': final int amount,
    'bookedAt': final bookedAtValue,
  }) {
    final bookedAt = readTime(bookedAtValue);
    return bookedAt == null
        ? null
        : CreditBooking(
            kind: CreditBookingKind.of(kind),
            cause: cause == null ? null : CreditExpiryCause.of(cause),
            actionKind: actionKind == null
                ? null
                : CreditActionKind.of(actionKind),
            amount: amount,
            bookedAt: bookedAt,
          );
  }
  return null;
}
