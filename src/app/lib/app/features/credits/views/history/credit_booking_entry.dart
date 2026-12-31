import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/credit_booking.dart';
import '../credit_entry.dart';
import '../credit_texts.dart';

/// Needs a [Material] ancestor.
class CreditBookingEntry extends StatelessWidget {
  const CreditBookingEntry({required this.booking, super.key});

  final CreditBooking booking;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final texts = translations.credits;
    final kinds = texts.history.kinds;
    final actionLabel = creditActionLabel(translations, booking.actionKind);
    final (icon, title, detail) = switch (booking.kind) {
      CreditBookingKind.startingCredits => (
        Symbols.redeem_rounded,
        kinds.startingCredits,
        null,
      ),
      CreditBookingKind.quota => (
        Symbols.event_repeat_rounded,
        kinds.quota,
        null,
      ),
      CreditBookingKind.debit => (
        Symbols.bolt_rounded,
        actionLabel,
        kinds.debit,
      ),
      CreditBookingKind.reversal => (
        Symbols.undo_rounded,
        actionLabel,
        kinds.reversal,
      ),
      CreditBookingKind.correction => (
        Symbols.tune_rounded,
        kinds.correction,
        null,
      ),
      CreditBookingKind.expiry => (
        Symbols.event_busy_rounded,
        kinds.expiry,
        _expiryCauseLabel(translations),
      ),
      CreditBookingKind.unknown => (
        Symbols.receipt_long_rounded,
        kinds.other,
        null,
      ),
    };
    final bookedAt = booking.bookedAt.toLocal();
    final amount = booking.amount;
    return CreditEntry(
      icon: icon,
      title: title,
      subtitle: [
        ?detail,
        texts.history.bookedAt(date: bookedAt, time: bookedAt),
      ].join('\n'),
      amount: amount < 0
          ? texts.amount.removed(amount: -amount)
          : texts.amount.added(amount: amount),
      spokenAmount: amount < 0
          ? texts.spokenAmount.removed(n: -amount)
          : texts.spokenAmount.added(n: amount),
    );
  }

  String? _expiryCauseLabel(Translations translations) {
    final texts = translations.credits.history.expiryCauses;
    return switch (booking.cause) {
      CreditExpiryCause.date => texts.date,
      CreditExpiryCause.subscription => texts.subscription,
      CreditExpiryCause.storeRefund => texts.storeRefund,
      CreditExpiryCause.unknown => texts.other,
      null => null,
    };
  }
}
