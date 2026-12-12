import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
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
  });
}
