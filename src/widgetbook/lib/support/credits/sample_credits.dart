import 'package:app/app/features/credits/models/credit_action_kind.dart';
import 'package:app/app/features/credits/models/credit_booking.dart';
import 'package:app/app/features/credits/models/credit_expiration.dart';
import 'package:app/app/features/credits/models/credit_history_state.dart';
import 'package:app/app/features/credits/models/credit_snapshot.dart';
import 'package:app/app/features/credits/models/credits.dart';
import 'package:app/app/features/credits/models/credits_state.dart';
import 'package:app/app/features/credits/models/subscription/subscription_card_state.dart';

final _periodEnd = DateTime(2026, 6, 1);

final sampleCreditPeriod = CreditPeriod(quota: 8, endsAt: _periodEnd);

final sampleCreditExpirations = [
  CreditExpiration(amount: 5, expiresAt: _periodEnd),
  CreditExpiration(amount: 7, expiresAt: DateTime(2026, 7, 9)),
];

final sampleRunningSubscription = SubscriptionCardRunning(
  isCancelled: false,
  endsOrRenewsAt: _periodEnd,
);

const sampleCreditPrices = [
  CreditPrice(actionKind: CreditActionKind.refineShoppingListItem, price: 3),
  CreditPrice(actionKind: CreditActionKind.unknown, price: 4),
];

CreditsAvailable sampleCredits({
  int balance = 12,
  CreditsOrigin origin = CreditsOrigin.own,
  bool hasPeriod = true,
  bool mayBeOutdated = false,
}) => CreditsAvailable(
  CreditSnapshot(
    credits: Credits(
      balance: balance,
      origin: origin,
      lots: [
        if (hasPeriod)
          for (final CreditExpiration(:amount, :expiresAt)
              in sampleCreditExpirations)
            CreditLot(remaining: amount, expiresAt: expiresAt),
      ],
      period: hasPeriod ? sampleCreditPeriod : null,
      prices: sampleCreditPrices,
    ),
    fetchedAt: DateTime(2026, 5, 12, 14, 3),
  ),
  mayBeOutdated: mayBeOutdated,
);

CreditBooking _booking(
  CreditBookingKind kind,
  int amount, {
  CreditActionKind? actionKind,
  CreditExpiryCause? cause,
}) => CreditBooking(
  kind: kind,
  cause: cause,
  actionKind: actionKind,
  amount: amount,
  bookedAt: DateTime(2026, 5, 12, 14, 3),
);

/// One booking for every text the history can show.
final sampleCreditBookings = [
  for (final actionKind in CreditActionKind.values) ...[
    _booking(CreditBookingKind.debit, -3, actionKind: actionKind),
    _booking(CreditBookingKind.reversal, 3, actionKind: actionKind),
  ],
  for (final cause in CreditExpiryCause.values)
    _booking(CreditBookingKind.expiry, -8, cause: cause),
  _booking(CreditBookingKind.expiry, 2, cause: CreditExpiryCause.date),
  _booking(CreditBookingKind.quota, 8),
  _booking(CreditBookingKind.startingCredits, 5),
  _booking(CreditBookingKind.correction, 4),
  _booking(CreditBookingKind.unknown, 1),
];

CreditHistoryLoaded sampleCreditHistory({
  OlderCreditBookings olderBookings = OlderCreditBookings.none,
}) => CreditHistoryLoaded(
  bookings: sampleCreditBookings,
  olderBookings: olderBookings,
);

const emptyCreditHistory = CreditHistoryLoaded(
  bookings: [],
  olderBookings: OlderCreditBookings.none,
);
