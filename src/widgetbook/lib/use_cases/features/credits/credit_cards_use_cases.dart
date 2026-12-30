import 'package:app/app/features/credits/models/credits.dart';
import 'package:app/app/features/credits/views/credit_balance_card.dart';
import 'package:app/app/features/credits/views/credit_entry.dart';
import 'package:app/app/features/credits/views/credit_prices_card.dart';
import 'package:app/app/features/credits/views/credit_texts.dart';
import 'package:app/app/features/credits/views/credit_validity_card.dart';
import 'package:app/app/ui_kit/components/lists/card_group.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../support/credits/sample_credits.dart';

@widgetbook.UseCase(
  name: 'Default',
  type: CreditBalanceCard,
  path: '[Features]/Credits',
)
Widget defaultCreditBalanceCard(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: CreditBalanceCard(
    balance: context.knobs.int.input(label: 'Balance', initialValue: 12),
    origin: context.knobs.object.dropdown(
      label: 'Origin',
      options: CreditsOrigin.values,
      labelBuilder: (origin) => origin.name,
    ),
  ),
);

@widgetbook.UseCase(
  name: 'All states',
  type: CreditBalanceCard,
  path: '[Features]/Credits',
)
Widget allStatesCreditBalanceCard(BuildContext context) =>
    SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: Column(
        spacing: AppSpacing.space12,
        children: [
          for (final origin in CreditsOrigin.values)
            for (final balance in const [12345, 0, -4])
              CreditBalanceCard(balance: balance, origin: origin),
        ],
      ),
    );

@widgetbook.UseCase(
  name: 'Default',
  type: CreditValidityCard,
  path: '[Features]/Credits',
)
Widget defaultCreditValidityCard(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: CreditValidityCard(
    period: sampleCreditPeriod,
    expirations: sampleCreditExpirations,
  ),
);

@widgetbook.UseCase(
  name: 'Without a period',
  type: CreditValidityCard,
  path: '[Features]/Credits',
)
Widget withoutPeriodCreditValidityCard(BuildContext context) =>
    SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: CreditValidityCard(
        period: null,
        expirations: sampleCreditExpirations,
      ),
    );

@widgetbook.UseCase(
  name: 'Without an expiry',
  type: CreditValidityCard,
  path: '[Features]/Credits',
)
Widget withoutExpiryCreditValidityCard(BuildContext context) =>
    SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: CreditValidityCard(
        period: sampleCreditPeriod,
        expirations: const [],
      ),
    );

@widgetbook.UseCase(
  name: 'Default',
  type: CreditPricesCard,
  path: '[Features]/Credits',
)
Widget defaultCreditPricesCard(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: const CreditPricesCard(prices: sampleCreditPrices),
);

@widgetbook.UseCase(
  name: 'Default',
  type: CreditEntry,
  path: '[Features]/Credits',
)
Widget defaultCreditEntry(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: CardGroup(
    children: [
      CreditEntry(
        icon: Symbols.bolt_rounded,
        title: context.t.credits.actions.refineShoppingListItem,
        amount: creditAmountLabel(context.t, 3),
        spokenAmount: spokenCreditAmount(context.t, 3),
      ),
      CreditEntry(
        icon: Symbols.bolt_rounded,
        title: context.t.credits.actions.refineShoppingListItem,
        amount: creditAmountLabel(context.t, 3),
        spokenAmount: spokenCreditAmount(context.t, 3),
        subtitle: context.t.credits.history.kinds.debit,
      ),
    ],
  ),
);

@widgetbook.UseCase(
  name: 'Large text',
  type: CreditEntry,
  path: '[Features]/Credits',
)
Widget largeTextCreditEntry(BuildContext context) =>
    MediaQuery.withClampedTextScaling(
      minScaleFactor: 2,
      child: Builder(builder: defaultCreditEntry),
    );
