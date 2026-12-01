import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/icon_choices.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: RoundIconButton,
  path: '[Components]',
)
Widget defaultRoundIconButton(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsets.all(AppSpacing.space24),
    child: RoundIconButton(
      icon: context.knobs.object.dropdown<IconData>(
        label: 'Icon',
        options: iconChoices.values.toList(),
        initialOption: Icons.settings,
        labelBuilder: (icon) =>
            iconChoices.entries.firstWhere((entry) => entry.value == icon).key,
      ),
      tooltip: context.t.home.settingsTooltip,
      onPressed: () {},
    ),
  ),
);
