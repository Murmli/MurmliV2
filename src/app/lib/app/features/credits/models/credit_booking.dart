import 'package:dart_mappable/dart_mappable.dart';

import 'credit_action_kind.dart';

part 'credit_booking.mapper.dart';

@MappableClass()
class CreditBooking with CreditBookingMappable {
  const CreditBooking({
    required this.kind,
    required this.cause,
    required this.actionKind,
    required this.amount,
    required this.bookedAt,
  });

  final CreditBookingKind kind;

  /// Only an expiry has one.
  final CreditExpiryCause? cause;

  /// Only a debit and a reversal have one.
  final CreditActionKind? actionKind;

  /// The change of the balance. Its sign is the direction, and even an expiry
  /// can raise the balance.
  final int amount;
  final DateTime bookedAt;
}

/// The names are the identifiers of the server.
@MappableEnum()
enum CreditBookingKind {
  startingCredits,
  quota,
  debit,
  reversal,
  correction,
  expiry,

  /// An identifier this version does not know.
  unknown;

  static CreditBookingKind of(String identifier) =>
      values.asNameMap()[identifier] ?? unknown;
}

/// The names are the identifiers of the server.
@MappableEnum()
enum CreditExpiryCause {
  date,
  subscription,
  storeRefund,

  /// An identifier this version does not know.
  unknown;

  static CreditExpiryCause of(String identifier) =>
      values.asNameMap()[identifier] ?? unknown;
}
