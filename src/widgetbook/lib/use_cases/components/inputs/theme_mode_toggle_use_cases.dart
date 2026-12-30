import 'package:app/app/ui_kit/components/inputs/theme_mode_toggle.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _width = 320.0;

@widgetbook.UseCase(
  name: 'Interactive',
  type: ThemeModeToggle,
  path: '[Components]/Inputs',
)
Widget interactiveThemeModeToggle(BuildContext context) => ValueDemo<ThemeMode>(
  key: const ValueKey('interactiveThemeModeToggle'),
  initialValue: ThemeMode.system,
  builder: (context, value, onChanged) => Center(
    child: SizedBox(width: _width, child: _toggle(context, value, onChanged)),
  ),
);

@widgetbook.UseCase(
  name: 'States',
  type: ThemeModeToggle,
  path: '[Components]/Inputs',
)
Widget statesThemeModeToggle(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.space24,
    children: [
      for (final (label, mode) in [
        ('Light', ThemeMode.light),
        ('System', ThemeMode.system),
        ('Dark', ThemeMode.dark),
      ])
        StateCell(
          label: label,
          width: _width,
          child: ValueDemo<ThemeMode>(
            key: ValueKey('statesThemeModeToggle $mode'),
            initialValue: mode,
            builder: _toggle,
          ),
        ),
    ],
  ),
);

Widget _toggle(
  BuildContext context,
  ThemeMode value,
  ValueChanged<ThemeMode> onChanged,
) {
  final translations = context.t.settings.theme;
  return ThemeModeToggle(
    value: value,
    onChanged: onChanged,
    lightLabel: translations.light,
    systemLabel: translations.system,
    darkLabel: translations.dark,
  );
}
