import 'package:app/app/features/credits/models/credit_action_kind.dart';
import 'package:app/app/features/credits/models/credit_booking.dart';
import 'package:app/app/features/credits/views/history/credit_booking_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../../../../helpers/pump/pump_view.dart';

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  Future<void> pumpBooking(
    WidgetTester tester, {
    required CreditBookingKind kind,
    required int amount,
    CreditExpiryCause? cause,
    CreditActionKind? actionKind,
  }) => pumpView(
    tester,
    CreditBookingEntry(
      booking: CreditBooking(
        kind: kind,
        cause: cause,
        actionKind: actionKind,
        amount: amount,
        bookedAt: DateTime(2026, 5, 12, 14, 3),
      ),
    ),
  );

  testWidgets('an expiry that raises the balance has a plus and its cause', (
    tester,
  ) async {
    await pumpBooking(
      tester,
      kind: CreditBookingKind.expiry,
      cause: CreditExpiryCause.date,
      amount: 2,
    );
    expect(find.text('Verfall'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    expect(
      find.text('Verfallsdatum erreicht\n12.05.2026, 14:03'),
      findsOneWidget,
    );
  });

  testWidgets('a debit has a minus and a reversal a plus, both name their '
      'function', (tester) async {
    for (final (kind, amount, label, detail) in [
      (CreditBookingKind.debit, -3, '−3', 'Abbuchung'),
      (CreditBookingKind.reversal, 3, '+3', 'Rückbuchung'),
    ]) {
      await pumpBooking(
        tester,
        kind: kind,
        actionKind: CreditActionKind.refineShoppingListItem,
        amount: amount,
      );
      expect(find.text('KI-Bearbeitung eines Eintrags'), findsOneWidget);
      expect(find.text(label), findsOneWidget);
      expect(find.textContaining(detail), findsOneWidget);
    }
  });

  testWidgets('unknown identifiers have a general text', (tester) async {
    await pumpBooking(tester, kind: CreditBookingKind.unknown, amount: 1);
    expect(find.text('Andere Buchung'), findsOneWidget);

    await pumpBooking(
      tester,
      kind: CreditBookingKind.expiry,
      cause: CreditExpiryCause.unknown,
      amount: -1,
    );
    expect(find.textContaining('Anderer Grund'), findsOneWidget);

    await pumpBooking(
      tester,
      kind: CreditBookingKind.debit,
      actionKind: CreditActionKind.unknown,
      amount: -1,
    );
    expect(find.text('Andere Funktion'), findsOneWidget);
  });
}
