import 'dart:math';

import 'package:dart_mappable/dart_mappable.dart';

import 'credits.dart';

part 'credit_expiration.mapper.dart';

@MappableClass()
class CreditExpiration with CreditExpirationMappable {
  const CreditExpiration({required this.amount, required this.expiresAt});

  final int amount;
  final DateTime expiresAt;
}

/// The credits that will expire, earliest first and together never more than
/// the balance: an overdrawn lot can push it below the sum of the others.
List<CreditExpiration> creditExpirationsOf(Credits credits) {
  final expirations = <CreditExpiration>[];
  var uncounted = credits.balance;
  for (final CreditLot(:remaining, :expiresAt) in credits.lots) {
    if (expiresAt == null || remaining <= 0) {
      continue;
    }
    if (uncounted <= 0) {
      break;
    }
    final amount = min(remaining, uncounted);
    uncounted -= amount;
    expirations.add(CreditExpiration(amount: amount, expiresAt: expiresAt));
  }
  return expirations;
}
