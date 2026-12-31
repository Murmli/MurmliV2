import 'package:app/app/features/shopping_list/views/entry/shopping_entry_field.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

Future<List<String>> _pumpField(
  WidgetTester tester, {
  String initialText = '',
}) async {
  final submitted = <String>[];
  await pumpView(
    tester,
    Align(
      alignment: Alignment.topCenter,
      child: ShoppingEntryField(
        placeholder: 'z. B. 2 l Milch',
        onSubmitted: submitted.add,
        initialText: initialText,
      ),
    ),
  );
  return submitted;
}

void main() {
  group('ShoppingEntryField', () {
    testWidgets('typed text is cut at 256 UTF-16 units before it is sent', (
      tester,
    ) async {
      final submitted = await _pumpField(tester);

      await tester.enterText(find.byType(TextField), 'a' * 300);
      await tester.pump();
      await tester.tap(find.byIcon(Symbols.arrow_upward_rounded));

      expect(submitted, ['a' * 256]);
    });

    testWidgets('a narrow screen at text scale 2 keeps the text field usable', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpView(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: AppSpacing.screenMargin,
                ),
                child: ShoppingEntryField(
                  placeholder: 'z. B. 2 l Milch',
                  onSubmitted: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(TextField)).width,
        greaterThanOrEqualTo(kMinInteractiveDimension),
      );
    });

    testWidgets('initial text is shown in the field', (tester) async {
      await _pumpField(tester, initialText: '2 Liter Milch');

      expect(find.text('2 Liter Milch'), findsOneWidget);
    });
  });
}
