import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/icon_choices.dart';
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
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Icon size',
  type: RoundIconButton,
  path: '[Components]',
)
Widget iconSizeRoundIconButton(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsets.all(AppSpacing.space24),
    child: RoundIconButton(
      icon: _iconKnob(context),
      iconSize: context.knobs.double.slider(
        label: 'Icon size',
        initialValue: 24,
        min: 16,
        max: 32,
      ),
      tooltip: context.t.home.settingsTooltip,
      onPressed: () {},
    ),
  ),
);
