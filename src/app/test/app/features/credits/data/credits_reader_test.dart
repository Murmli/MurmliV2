import 'package:app/app/features/credits/data/credits_reader.dart';
import 'package:app/app/features/credits/models/credit_action_kind.dart';
import 'package:app/app/features/credits/models/credits.dart';
import 'package:flutter_test/flutter_test.dart';

// All amounts, prices and times are invented.
Map<String, Object?> _body([Map<String, Object?> changes = const {}]) => {
  'balance': 41,
  'origin': 'own',
  'lots': <Object?>[],
  'period': null,
  'prices': <Object?>[],
  ...changes,
};

void main() {
  group('readCredits', () {
    test('a full answer gives every value', () {
      final credits = readCredits(
        _body({
          'origin': 'payer',
          'lots': [
            {'remaining': 44, 'expiresAt': 1000},
            {'remaining': -3, 'expiresAt': null},
          ],
          'period': {'quota': 77, 'endsAt': 2000},
          'prices': [
            {'actionKind': 'refineShoppingListItem', 'price': 13},
          ],
          'addedLater': true,
        }),
      );

      expect(
        credits,
        Credits(
          balance: 41,
          origin: CreditsOrigin.payer,
          lots: [
            CreditLot(
              remaining: 44,
              expiresAt: DateTime.fromMillisecondsSinceEpoch(1000, isUtc: true),
            ),
            const CreditLot(remaining: -3, expiresAt: null),
          ],
          period: CreditPeriod(
            quota: 77,
            endsAt: DateTime.fromMillisecondsSinceEpoch(2000, isUtc: true),
          ),
          prices: const [
            CreditPrice(
              actionKind: CreditActionKind.refineShoppingListItem,
              price: 13,
            ),
          ],
        ),
      );
    });

    test('an answer without period and lots leaves them out', () {
      expect(
        readCredits(_body()),
        const Credits(
          balance: 41,
          origin: CreditsOrigin.own,
          lots: [],
          period: null,
          prices: [],
        ),
      );
    });

    for (final balance in [0, -7]) {
      test('a balance of $balance is read', () {
        expect(readCredits(_body({'balance': balance}))?.balance, balance);
      });
    }

    test('unknown identifiers become unknown and the rest stays', () {
      expect(
        readCredits(
          _body({
            'origin': 'somebody',
            'prices': [
              {'actionKind': 'somethingNew', 'price': 13},
            ],
          }),
        ),
        const Credits(
          balance: 41,
          origin: CreditsOrigin.unknown,
          lots: [],
          period: null,
          prices: [
            CreditPrice(actionKind: CreditActionKind.unknown, price: 13),
          ],
        ),
      );
    });

    for (final (description, body) in [
      ('no body', null),
      ('a text', 'credits'),
      ('an account', {'id': 'account'}),
      ('no balance', _body()..remove('balance')),
      ('a balance as text', _body({'balance': '41'})),
      ('a missing origin', _body({'origin': null})),
      ('lots of another type', _body({'lots': 1})),
      (
        'an unreadable lot among readable ones',
        _body({
          'lots': [
            {'remaining': 41, 'expiresAt': null},
            {'remaining': 'some', 'expiresAt': null},
          ],
        }),
      ),
      (
        'a time no date can hold',
        _body({
          'lots': [
            {'remaining': 41, 'expiresAt': 8640000000000001},
          ],
        }),
      ),
      (
        'an unreadable period',
        _body({
          'period': {'quota': 77},
        }),
      ),
      (
        'a price as text',
        _body({
          'prices': [
            {'actionKind': 'refineShoppingListItem', 'price': '13'},
          ],
        }),
      ),
    ]) {
      test('$description gives null', () {
        expect(readCredits(body), isNull);
      });
    }
  });
}
