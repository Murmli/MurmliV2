import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../models/credit_expiration.dart';
import '../models/credits.dart';
import 'credit_entry.dart';
import 'credit_texts.dart';

class CreditValidityCard extends StatelessWidget {
  const CreditValidityCard({
    required this.period,
    required this.expirations,
    super.key,
  });

  final CreditPeriod? period;
  final List<CreditExpiration> expirations;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final texts = translations.credits.validity;
    return SectionCard(
      title: texts.section,
      children: [
        if (period case CreditPeriod(:final quota, :final endsAt))
          CreditEntry(
            icon: Symbols.event_repeat_rounded,
            title: texts.quota,
            subtitle: texts.quotaEnd(date: endsAt.toLocal()),
            amount: creditAmountLabel(translations, quota),
            spokenAmount: spokenCreditAmount(translations, quota),
          ),
        for (final CreditExpiration(:amount, :expiresAt) in expirations)
          CreditEntry(
            icon: Symbols.event_busy_rounded,
            title: texts.expiry,
            subtitle: texts.expiryDate(date: expiresAt.toLocal()),
            amount: creditAmountLabel(translations, amount),
            spokenAmount: spokenCreditAmount(translations, amount),
          ),
      ],
    );
  }
}
