import 'package:app/app/features/credits/data/credit_bookings_reader.dart';
import 'package:app/app/features/credits/models/credit_action_kind.dart';
import 'package:app/app/features/credits/models/credit_booking.dart';
import 'package:flutter_test/flutter_test.dart';

// All amounts and times are invented.
Map<String, Object?> _booking([Map<String, Object?> changes = const {}]) => {
  'kind': 'debit',
  'cause': null,
  'actionKind': 'refineShoppingListItem',
  'amount': -13,
  'bookedAt': 1000,
  ...changes,
};

Map<String, Object?> _page(List<Object?> bookings) => {
  'bookings': bookings,
  'nextCursor': null,
};

void main() {
  test('an expiry that raises the balance keeps its sign and its cause', () {
    final page = readCreditBookings(
      _page([
        _booking({
          'kind': 'expiry',
          'cause': 'storeRefund',
          'actionKind': null,
          'amount': 7,
        }),
      ]),
    );

    expect(
      page?.bookings.single,
      CreditBooking(
        kind: CreditBookingKind.expiry,
        cause: CreditExpiryCause.storeRefund,
        actionKind: null,
        amount: 7,
        bookedAt: DateTime.fromMillisecondsSinceEpoch(1000, isUtc: true),
      ),
    );
  });

  test('unknown identifiers become unknown and the amount stays', () {
    final booking = readCreditBookings(
      _page([
        _booking({'kind': 'gift', 'cause': 'mood', 'actionKind': 'cook'}),
      ]),
    )?.bookings.single;

    expect(
      (booking?.kind, booking?.cause, booking?.actionKind, booking?.amount),
      (
        CreditBookingKind.unknown,
        CreditExpiryCause.unknown,
        CreditActionKind.unknown,
        -13,
      ),
    );
  });

  for (final (description, body) in [
    ('an account', {'id': 'account'}),
    ('a cursor of another type', {..._page([]), 'nextCursor': 1}),
    (
      'an unreadable booking among readable ones',
      _page([
        _booking(),
        _booking({'amount': '13'}),
      ]),
    ),
    ('a booking without a time', _page([_booking()..remove('bookedAt')])),
  ]) {
    test('$description gives null', () {
      expect(readCreditBookings(body), isNull);
    });
  }
}
