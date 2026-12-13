import 'package:app/app/ui_kit/components/inputs/labeled_text_field.dart';
import 'package:app/app/ui_kit/components/inputs/pill_input_field.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

OutlineInputBorder _borderIn(
  InputDecoration decoration,
  Set<WidgetState> states,
) =>
    WidgetStateProperty.resolveAs(decoration.border, states)!
        as OutlineInputBorder;

void main() {
  Future<InputDecoration> pumpField(WidgetTester tester, Widget field) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Align(alignment: Alignment.topCenter, child: field),
        ),
      ),
    );
    return tester
        .widget<InputDecorator>(find.byType(InputDecorator))
        .decoration;
  }

  Future<InputDecoration> pumpTextField(WidgetTester tester) =>
      pumpField(tester, const TextField());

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

        final border = _borderIn(decoration, {});
        expect(border.borderRadius, BorderRadius.circular(28));
        expect(border.borderSide, BorderSide(color: AppColors.light.line));
      },
    );

    testWidgets(
      'a focused text field has a 2 wide border in the primary text color',
      (tester) async {
        final decoration = await pumpTextField(tester);

        final border = _borderIn(decoration, {WidgetState.focused});
        expect(
          border.borderSide,
          BorderSide(color: AppColors.light.primaryText, width: 2),
        );
      },
    );

    testWidgets('a text field with an error has a border in red', (
      tester,
    ) async {
      final decoration = await pumpTextField(tester);

      expect(
        _borderIn(decoration, {WidgetState.error}).borderSide,
        BorderSide(color: AppColors.light.categoryRed),
      );
      expect(
        _borderIn(decoration, {
          WidgetState.error,
          WidgetState.focused,
        }).borderSide,
        BorderSide(color: AppColors.light.categoryRed, width: 2),
      );
    });

    testWidgets('a disabled text field keeps the border in the line color', (
      tester,
    ) async {
      final decoration = await pumpTextField(tester);

      expect(
        _borderIn(decoration, {WidgetState.disabled}).borderSide,
        BorderSide(color: AppColors.light.line),
      );
    });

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

    testWidgets('a labeled text field draws no field border of its own', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      final decoration = await pumpField(
        tester,
        LabeledTextField(label: 'Name', controller: controller),
      );

      expect(
        _stateBorders(decoration),
        everyElement(isNot(isA<OutlineInputBorder>())),
      );
    });

    testWidgets('a pill input field draws no field border of its own', (
      tester,
    ) async {
      final decoration = await pumpField(
        tester,
        PillInputField(
          hint: 'Artikel hinzufügen',
          label: 'Neuer Artikel',
          sendLabel: 'Senden',
          onSubmitted: (_) {},
        ),
      );

      expect(
        _stateBorders(decoration),
        everyElement(isNot(isA<OutlineInputBorder>())),
      );
    });
  });
}

List<InputBorder?> _stateBorders(InputDecoration decoration) => [
  decoration.border,
  decoration.enabledBorder,
  decoration.focusedBorder,
  decoration.errorBorder,
  decoration.focusedErrorBorder,
  decoration.disabledBorder,
];
