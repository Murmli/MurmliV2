import 'package:app/app/features/credits/models/credit_expiration.dart';
import 'package:app/app/features/credits/models/credits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final first = DateTime.utc(2026, 6, 1);
  final second = DateTime.utc(2026, 7, 9);

  Credits creditsWith(int balance, List<CreditLot> lots) => Credits(
    balance: balance,
    origin: CreditsOrigin.own,
    lots: lots,
    period: null,
    prices: const [],
  );

  test('lots without a date or with nothing left do not expire', () {
    expect(
      creditExpirationsOf(
        creditsWith(12, [
          CreditLot(remaining: -2, expiresAt: first),
          CreditLot(remaining: 5, expiresAt: second),
          const CreditLot(remaining: 9, expiresAt: null),
        ]),
      ),
      [CreditExpiration(amount: 5, expiresAt: second)],
    );
  });

  test('an overdrawn lot limits the later expirations to the balance', () {
    expect(
      creditExpirationsOf(
        creditsWith(6, [
          CreditLot(remaining: 5, expiresAt: first),
          CreditLot(remaining: 4, expiresAt: second),
          const CreditLot(remaining: -3, expiresAt: null),
        ]),
      ),
      [
        CreditExpiration(amount: 5, expiresAt: first),
        CreditExpiration(amount: 1, expiresAt: second),
      ],
    );
  });

  test('without a balance above 0 nothing expires', () {
    for (final balance in [0, -1]) {
      expect(
        creditExpirationsOf(
          creditsWith(balance, [
            CreditLot(remaining: 5, expiresAt: first),
            CreditLot(remaining: balance - 5, expiresAt: null),
          ]),
        ),
        isEmpty,
      );
    }
  });
}
