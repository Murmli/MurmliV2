import '../models/credit_action_kind.dart';
import '../models/credits.dart';
import 'answer_values.dart';

/// The body of an answer of `GET /v1/credits`, `null` when any part of it is
/// unreadable: a missing lot or price would make the rest wrong.
Credits? readCredits(Object? body) {
  if (body case {
    'balance': final int balance,
    'origin': final String origin,
    'lots': final List<Object?> lotValues,
    'period': final Object? periodValue,
    'prices': final List<Object?> priceValues,
  }) {
    final lots = readAll(lotValues, _readLot);
    final period = _readPeriod(periodValue);
    final prices = readAll(priceValues, _readPrice);
    if (lots == null ||
        prices == null ||
        (period == null && periodValue != null)) {
      return null;
    }
    return Credits(
      balance: balance,
      origin: CreditsOrigin.of(origin),
      lots: lots,
      period: period,
      prices: prices,
    );
  }
  return null;
}

CreditLot? _readLot(Object? lot) => switch (lot) {
  {'remaining': final int remaining, 'expiresAt': null} => CreditLot(
    remaining: remaining,
    expiresAt: null,
  ),
  {'remaining': final int remaining, 'expiresAt': final expiresAtValue} =>
    switch (readTime(expiresAtValue)) {
      final expiresAt? => CreditLot(remaining: remaining, expiresAt: expiresAt),
      null => null,
    },
  _ => null,
};

CreditPeriod? _readPeriod(Object? period) => switch (period) {
  {'quota': final int quota, 'endsAt': final endsAtValue} => switch (readTime(
    endsAtValue,
  )) {
    final endsAt? => CreditPeriod(quota: quota, endsAt: endsAt),
    null => null,
  },
  _ => null,
};

CreditPrice? _readPrice(Object? price) => switch (price) {
  {'actionKind': final String actionKind, 'price': final int price} =>
    CreditPrice(actionKind: CreditActionKind.of(actionKind), price: price),
  _ => null,
};
