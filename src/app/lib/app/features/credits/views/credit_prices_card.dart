import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../models/credits.dart';
import 'credit_entry.dart';
import 'credit_texts.dart';

class CreditPricesCard extends StatelessWidget {
  const CreditPricesCard({required this.prices, super.key});

  final List<CreditPrice> prices;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    return SectionCard(
      title: translations.credits.prices,
      children: [
        for (final CreditPrice(:actionKind, :price) in prices)
          CreditEntry(
            icon: Symbols.bolt_rounded,
            title: creditActionLabel(translations, actionKind),
            amount: creditAmountLabel(translations, price),
            spokenAmount: spokenCreditAmount(translations, price),
          ),
      ],
    );
  }
}
