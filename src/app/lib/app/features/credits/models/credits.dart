import 'package:dart_mappable/dart_mappable.dart';

import 'credit_action_kind.dart';

part 'credits.mapper.dart';

@MappableClass()
class Credits with CreditsMappable {
  const Credits({
    required this.balance,
    required this.origin,
    required this.lots,
    required this.period,
    required this.prices,
  });

  /// May be 0 or below.
  final int balance;
  final CreditsOrigin origin;

  /// Earliest expiry first, without used-up lots.
  final List<CreditLot> lots;

  /// `null` does not mean that there is no subscription.
  final CreditPeriod? period;
  final List<CreditPrice> prices;
}

/// Whose balance it is. The names are the identifiers of the server.
@MappableEnum()
enum CreditsOrigin {
  own,
  payer,

  /// An identifier this version does not know.
  unknown;

  static CreditsOrigin of(String identifier) =>
      values.asNameMap()[identifier] ?? unknown;
}

@MappableClass()
class CreditLot with CreditLotMappable {
  const CreditLot({required this.remaining, required this.expiresAt});

  /// May be below 0.
  final int remaining;

  /// `null` when the lot never expires.
  final DateTime? expiresAt;
}

@MappableClass()
class CreditPeriod with CreditPeriodMappable {
  const CreditPeriod({required this.quota, required this.endsAt});

  /// The full amount the period brought, not what is left of it.
  final int quota;
  final DateTime endsAt;
}

@MappableClass()
class CreditPrice with CreditPriceMappable {
  const CreditPrice({required this.actionKind, required this.price});

  final CreditActionKind actionKind;
  final int price;
}
