import '../models/credit_action_kind.dart';
import '../models/credits.dart';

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
    final lots = _readAll(lotValues, _readLot);
    final period = _readPeriod(periodValue);
    final prices = _readAll(priceValues, _readPrice);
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

List<Element>? _readAll<Element extends Object>(
  List<Object?> values,
  Element? Function(Object? value) read,
) {
  final elements = values.map(read).nonNulls.toList();
  return elements.length == values.length ? elements : null;
}

CreditLot? _readLot(Object? lot) => switch (lot) {
  {'remaining': final int remaining, 'expiresAt': null} => CreditLot(
    remaining: remaining,
    expiresAt: null,
  ),
  {'remaining': final int remaining, 'expiresAt': final int expiresAt}
      when _isTime(expiresAt) =>
    CreditLot(remaining: remaining, expiresAt: _timeOf(expiresAt)),
  _ => null,
};

CreditPeriod? _readPeriod(Object? period) => switch (period) {
  {'quota': final int quota, 'endsAt': final int endsAt} when _isTime(endsAt) =>
    CreditPeriod(quota: quota, endsAt: _timeOf(endsAt)),
  _ => null,
};

CreditPrice? _readPrice(Object? price) => switch (price) {
  {'actionKind': final String actionKind, 'price': final int price} =>
    CreditPrice(actionKind: CreditActionKind.of(actionKind), price: price),
  _ => null,
};

// DateTime throws beyond this range.
bool _isTime(int milliseconds) => milliseconds.abs() <= 8640000000000000;

DateTime _timeOf(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
