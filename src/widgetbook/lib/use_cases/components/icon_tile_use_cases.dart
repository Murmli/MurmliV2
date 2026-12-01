import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/icon_choices.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: IconTile, path: '[Components]')
Widget defaultIconTile(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsets.all(AppSpacing.space24),
    child: IconTile(
      icon: context.knobs.object.dropdown<IconData>(
        label: 'Icon',
        options: iconChoices.values.toList(),
        initialOption: Icons.settings,
        labelBuilder: (icon) =>
            iconChoices.entries.firstWhere((entry) => entry.value == icon).key,
      ),
    ),
  ),
);

@widgetbook.UseCase(name: 'Icon variants', type: IconTile, path: '[Components]')
Widget iconVariantsIconTile(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsets.all(AppSpacing.space24),
    child: Wrap(
      spacing: AppSpacing.space12,
      runSpacing: AppSpacing.space12,
      children: [for (final icon in iconChoices.values) IconTile(icon: icon)],
    ),
  ),
);
