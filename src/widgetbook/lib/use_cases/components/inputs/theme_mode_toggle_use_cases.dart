import 'package:app/app/ui_kit/components/inputs/theme_mode_toggle.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _width = 320.0;

@widgetbook.UseCase(
  name: 'Interactive',
  type: ThemeModeToggle,
  path: '[Components]/Inputs',
)
Widget interactiveThemeModeToggle(BuildContext context) =>
    const _ThemeModeToggleDemo();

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
          child: _toggle(context, mode, (_) {}),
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

class _ThemeModeToggleDemo extends StatefulWidget {
  const _ThemeModeToggleDemo();

  @override
  State<_ThemeModeToggleDemo> createState() => _ThemeModeToggleDemoState();
}

class _ThemeModeToggleDemoState extends State<_ThemeModeToggleDemo> {
  ThemeMode _value = ThemeMode.system;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: _width,
      child: _toggle(
        context,
        _value,
        (themeMode) => setState(() => _value = themeMode),
      ),
    ),
  );
}
