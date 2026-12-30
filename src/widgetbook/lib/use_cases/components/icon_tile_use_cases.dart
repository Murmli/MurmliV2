import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/icon_choices.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: IconTile, path: '[Components]')
Widget defaultIconTile(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: IconTile(
      icon: context.knobs.object.dropdown<IconData>(
        label: 'Icon',
        options: iconChoices.values.toList(),
        initialOption: Symbols.settings_rounded,
        labelBuilder: iconChoiceLabel,
      ),
      tone: context.knobs.object.dropdown<IconTileTone>(
        label: 'Tone',
        options: IconTileTone.values,
        initialOption: IconTileTone.brand,
        labelBuilder: (tone) => tone.name,
      ),
      size: context.knobs.object.dropdown<IconTileSize>(
        label: 'Size',
        options: IconTileSize.values,
        initialOption: IconTileSize.small,
        labelBuilder: (size) => size.name,
      ),
      shape: context.knobs.object.dropdown<IconTileShape>(
        label: 'Shape',
        options: IconTileShape.values,
        initialOption: IconTileShape.roundedSquare,
        labelBuilder: (shape) => shape.name,
      ),
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Tones and sizes',
  type: IconTile,
  path: '[Components]',
)
Widget tonesAndSizesIconTile(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
    children: [
      for (final size in IconTileSize.values)
        for (final tone in IconTileTone.values)
          StateCell(
            label: '${size.name}, ${tone.name}',
            child: IconTile(
              icon: Symbols.settings_rounded,
              tone: tone,
              size: size,
            ),
          ),
    ],
  ),
);

@widgetbook.UseCase(name: 'Icon variants', type: IconTile, path: '[Components]')
Widget iconVariantsIconTile(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Wrap(
      spacing: AppSpacing.space12,
      runSpacing: AppSpacing.space12,
      children: [for (final icon in iconChoices.values) IconTile(icon: icon)],
    ),
  ),
);

@widgetbook.UseCase(name: 'Circle', type: IconTile, path: '[Components]')
Widget circleIconTile(BuildContext context) => const Center(
  child: Padding(
    padding: EdgeInsetsDirectional.all(AppSpacing.space24),
    child: IconTile(
      icon: Symbols.person_rounded,
      tone: IconTileTone.neutral,
      size: IconTileSize.medium,
      shape: IconTileShape.circle,
    ),
  ),
);
