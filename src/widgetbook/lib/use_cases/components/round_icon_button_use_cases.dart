import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_label.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/icon_choices.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

IconData _iconKnob(BuildContext context) => context.knobs.object.dropdown(
  label: 'Icon',
  options: iconChoices.values.toList(),
  initialOption: Icons.settings,
  labelBuilder: (icon) =>
      iconChoices.entries.firstWhere((entry) => entry.value == icon).key,
);

@widgetbook.UseCase(
  name: 'Default',
  type: RoundIconButton,
  path: '[Components]',
)
Widget defaultRoundIconButton(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsets.all(AppSpacing.space24),
    child: RoundIconButton(
      icon: _iconKnob(context),
      tooltip: context.t.home.settingsTooltip,
      onPressed: () {},
      variant: context.knobs.object.dropdown<RoundIconButtonVariant>(
        label: 'Variant',
        options: RoundIconButtonVariant.values,
        initialOption: RoundIconButtonVariant.elevated,
        labelBuilder: (variant) => variant.name,
      ),
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Variants',
  type: RoundIconButton,
  path: '[Components]',
)
Widget variantsRoundIconButton(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsets.all(AppSpacing.space24),
    child: Wrap(
      spacing: AppSpacing.space16,
      runSpacing: AppSpacing.space16,
      children: [
        for (final variant in RoundIconButtonVariant.values)
          StateCell(
            label: variant.name,
            child: RoundIconButton(
              icon: Icons.settings,
              tooltip: context.t.home.settingsTooltip,
              onPressed: () {},
              variant: variant,
            ),
          ),
      ],
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Disabled',
  type: RoundIconButton,
  path: '[Components]',
)
Widget disabledRoundIconButton(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsets.all(AppSpacing.space24),
    child: Wrap(
      spacing: AppSpacing.space16,
      runSpacing: AppSpacing.space16,
      children: [
        for (final variant in RoundIconButtonVariant.values)
          StateCell(
            label: variant.name,
            child: RoundIconButton(
              icon: Icons.arrow_upward,
              tooltip: context.t.shoppingList.categoryOrder.moveUp(
                name: marketCategoryLabel(context.t, MarketCategory.vegetables),
              ),
              variant: variant,
            ),
          ),
      ],
    ),
  ),
);
