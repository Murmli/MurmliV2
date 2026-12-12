import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<InputDecoration> pumpTextField(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Align(alignment: Alignment.topCenter, child: TextField()),
        ),
      ),
    );
    return tester
        .widget<InputDecorator>(find.byType(InputDecorator))
        .decoration;
  }

  group('input decoration theme', () {
    testWidgets('a text field is filled with the surface color', (
      tester,
    ) async {
      final decoration = await pumpTextField(tester);

      expect(decoration.filled, isTrue);
      expect(decoration.fillColor, AppColors.light.surface);
    });

    testWidgets(
      'an enabled text field has a pill border of radius 28 in the line color',
      (tester) async {
        final decoration = await pumpTextField(tester);

        final border = decoration.enabledBorder! as OutlineInputBorder;
        expect(border.borderRadius, BorderRadius.circular(28));
        expect(border.borderSide, BorderSide(color: AppColors.light.line));
      },
    );

    testWidgets(
      'a focused text field has a 2 wide border in the primary text color',
      (tester) async {
        final decoration = await pumpTextField(tester);

        final border = decoration.focusedBorder! as OutlineInputBorder;
        expect(
          border.borderSide,
          BorderSide(color: AppColors.light.primaryText, width: 2),
        );
      },
    );

    testWidgets(
      'a text field pads its content 20 horizontally and 9 vertically',
      (tester) async {
        final decoration = await pumpTextField(tester);

        expect(
          decoration.contentPadding,
          const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space20,
            vertical: 9,
          ),
        );
      },
    );

    testWidgets('a text field is at least 56 high and renders 56 high', (
      tester,
    ) async {
      final decoration = await pumpTextField(tester);

      expect(decoration.constraints!.minHeight, 56);
      expect(tester.getSize(find.byType(TextField)).height, 56);
    });
  });
}
