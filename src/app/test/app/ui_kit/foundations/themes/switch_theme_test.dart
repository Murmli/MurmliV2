import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final themes = {
    'light': (theme: AppTheme.light, colors: AppColors.light),
    'dark': (theme: AppTheme.dark, colors: AppColors.dark),
  };

  group('switch theme', () {
    for (final MapEntry(key: name, value: variant) in themes.entries) {
      final thumbColor = variant.theme.switchTheme.thumbColor!;

      test(
        'the $name thumb of a selected enabled switch is the surface color',
        () {
          expect(
            thumbColor.resolve({WidgetState.selected}),
            variant.colors.surface,
          );
        },
      );

      test(
        'the $name thumb of a selected disabled switch keeps the Material default',
        () {
          expect(
            thumbColor.resolve({WidgetState.selected, WidgetState.disabled}),
            isNull,
          );
        },
      );

      test(
        'the $name thumb of an unselected switch keeps the Material default',
        () {
          expect(thumbColor.resolve({}), isNull);
        },
      );
    }
  });
}
