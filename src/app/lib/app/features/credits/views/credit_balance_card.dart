import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/card_group.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../models/credits.dart';
import 'credit_texts.dart';

const _symbolSize = 36.0;

class CreditBalanceCard extends StatelessWidget {
  const CreditBalanceCard({
    required this.balance,
    required this.origin,
    super.key,
  });

  final int balance;
  final CreditsOrigin origin;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final originLabel = switch (origin) {
      CreditsOrigin.own => translations.credits.balance.own,
      CreditsOrigin.payer => translations.credits.balance.family,
      CreditsOrigin.unknown => translations.credits.balance.other,
    };
    return Semantics(
      container: true,
      label: '$originLabel, ${spokenCreditAmount(translations, balance)}',
      excludeSemantics: true,
      child: CardGroup(
        variant: CardGroupVariant.feature,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
            child: Center(
              child: Column(
                spacing: AppSpacing.space4,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: AppSpacing.space4,
                      children: [
                        Icon(
                          Symbols.bolt_rounded,
                          size: MediaQuery.textScalerOf(context)
                              .scale(_symbolSize),
                          color: colors.primaryText,
                        ),
                        Text(
                          creditAmountLabel(translations, balance),
                          style: textTheme.displayMedium,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    originLabel,
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
