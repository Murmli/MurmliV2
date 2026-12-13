import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/app/ui_kit/foundations/themes/snack_bar_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('snack bar theme', () {
    testWidgets(
      'a snack bar floats within the screen margin and is filled with ink',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: SizedBox.shrink()),
          ),
        );
        tester
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
            .showSnackBar(const SnackBar(content: Text('Hinweis')));
        await tester.pumpAndSettle();

        final snackBarMaterial = find.descendant(
          of: find.byType(SnackBar),
          matching: find.byType(Material),
        );
        expect(
          tester.getTopLeft(snackBarMaterial.first).dx,
          AppSpacing.screenMargin,
        );
        expect(
          tester.widget<Material>(snackBarMaterial.first).color,
          AppColors.light.ink,
        );
      },
    );

    for (final (name, colors) in [
      ('light', AppColors.light),
      ('dark', AppColors.dark),
    ]) {
      test('the action of a snack bar is readable on it in $name mode', () {
        final theme = buildSnackBarTheme(colors);

        expect(
          _contrastRatio(theme.actionTextColor!, theme.backgroundColor!),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  });
}

double _contrastRatio(Color first, Color second) {
  final luminances = [first.computeLuminance(), second.computeLuminance()]
    ..sort();
  return (luminances.last + 0.05) / (luminances.first + 0.05);
}
