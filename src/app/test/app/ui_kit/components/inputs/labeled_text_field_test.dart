import 'package:app/app/ui_kit/components/inputs/labeled_text_field.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

const _label = 'Name der Liste';

Future<TextEditingController> _pumpField(
  WidgetTester tester, {
  int? maxLength,
  bool hasError = false,
  LabeledTextFieldShape shape = LabeledTextFieldShape.rounded,
}) async {
  final controller = TextEditingController();
  addTearDown(controller.dispose);
  await pumpComponent(
    tester,
    Align(
      alignment: Alignment.topCenter,
      child: LabeledTextField(
        label: _label,
        controller: controller,
        shape: shape,
        maxLength: maxLength,
        hasError: hasError,
      ),
    ),
  );
  return controller;
}

final _decoratedContainer = find.byWidgetPredicate(
  (widget) => widget is Container && widget.foregroundDecoration != null,
);

Color _borderColor(WidgetTester tester) {
  final container = tester.widget<Container>(_decoratedContainer);
  final decoration = container.foregroundDecoration! as ShapeDecoration;
  return (decoration.shape as RoundedRectangleBorder).side.color;
}

Future<void> _enterText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

void main() {
  group('LabeledTextField', () {
    group('length limit', () {
      testWidgets('200 emoji pasted into a 256 field leave 128 emoji', (
        tester,
      ) async {
        final controller = await _pumpField(tester, maxLength: 256);

        await _enterText(tester, '😀' * 200);

        expect(controller.text, '😀' * 128);
      });

      testWidgets('200 emoji pasted into a 255 field leave 127 emoji', (
        tester,
      ) async {
        final controller = await _pumpField(tester, maxLength: 255);

        await _enterText(tester, '😀' * 200);

        expect(controller.text, '😀' * 127);
      });

      testWidgets('150 letters are cut silently at 100 without a counter', (
        tester,
      ) async {
        final controller = await _pumpField(tester, maxLength: 100);

        await _enterText(tester, 'a' * 150);

        expect(controller.text, 'a' * 100);
        expect(find.textContaining('100'), findsNothing);
      });

      testWidgets('without maxLength the text is not cut', (tester) async {
        final controller = await _pumpField(tester);

        await _enterText(tester, 'a' * 300);

        expect(controller.text, hasLength(300));
      });
    });

    group('label and error', () {
      testWidgets('label and field are one semantics node', (tester) async {
        final handle = tester.ensureSemantics();
        await _pumpField(tester);

        expect(find.semantics.byLabel(_label), findsOneWidget);
        expect(
          tester.getSemantics(find.byType(TextField)),
          isSemantics(label: _label, isTextField: true),
        );
        handle.dispose();
      });

      testWidgets('the error state draws a red border and no extra text', (
        tester,
      ) async {
        await _pumpField(tester, hasError: true);

        final colors = tester.element(find.byType(LabeledTextField)).colors;
        expect(_borderColor(tester), colors.categoryRed);
        expect(find.byType(Text), findsOneWidget);
      });

      testWidgets('without the error state the border is not red', (
        tester,
      ) async {
        await _pumpField(tester);

        final colors = tester.element(find.byType(LabeledTextField)).colors;
        expect(_borderColor(tester), isNot(colors.categoryRed));
      });

      for (final shape in LabeledTextFieldShape.values) {
        testWidgets('the ${shape.name} shape shows label and field', (
          tester,
        ) async {
          await _pumpField(tester, shape: shape);

          expect(find.text(_label), findsOneWidget);
          expect(find.byType(TextField), findsOneWidget);
        });

        testWidgets('the ${shape.name} shape centers the text vertically', (
          tester,
        ) async {
          await _pumpField(tester, shape: shape);

          expect(
            tester.getCenter(find.byType(EditableText)).dy,
            moreOrLessEquals(
              tester.getCenter(_decoratedContainer).dy,
              epsilon: 1,
            ),
          );
        });
      }
    });
  });
}
