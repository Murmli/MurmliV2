import 'package:app/app/features/credits/models/credits_state.dart';
import 'package:app/app/features/credits/views/credit_balance_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../support/credits/sample_credits.dart';

@widgetbook.UseCase(
  name: 'Default',
  type: CreditBalanceButton,
  path: '[Features]/Credits',
)
Widget defaultCreditBalanceButton(BuildContext context) => Center(
  child: CreditBalanceButton(
    state: sampleCredits(
      balance: context.knobs.int.input(label: 'Balance', initialValue: 12),
      mayBeOutdated: context.knobs.boolean(label: 'May be outdated'),
    ),
    onTap: () {},
  ),
);

@widgetbook.UseCase(
  name: 'All states',
  type: CreditBalanceButton,
  path: '[Features]/Credits',
)
Widget allStatesCreditBalanceButton(BuildContext context) => Center(
  child: Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (final state in [
        const CreditsLoading(),
        sampleCredits(),
        sampleCredits(mayBeOutdated: true),
        sampleCredits(balance: 0),
        sampleCredits(balance: -4),
        sampleCredits(balance: 1234),
      ])
        CreditBalanceButton(state: state, onTap: () {}),
    ],
  ),
);
