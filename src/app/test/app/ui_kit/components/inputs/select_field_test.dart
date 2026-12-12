import 'package:app/app/ui_kit/components/inputs/select_field.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

Future<void> _pumpField(WidgetTester tester, VoidCallback onTap) =>
    pumpComponent(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: SelectField(label: 'Kategorie', value: 'Gemüse', onTap: onTap),
      ),
    );

void main() {
  group('SelectField', () {
    testWidgets('a tap on the value calls onTap once', (tester) async {
      var taps = 0;
      await _pumpField(tester, () => taps++);

      await tester.tap(find.text('Gemüse'));

      expect(taps, 1);
    });

    testWidgets('a tap on the chevron calls onTap once', (tester) async {
      var taps = 0;
      await _pumpField(tester, () => taps++);

      await tester.tap(find.byIcon(Symbols.expand_more_rounded));

      expect(taps, 1);
    });

    testWidgets('the screen reader reads label and value as one button', (
      tester,
    ) async {
      await _pumpField(tester, () {});

      expect(
        tester.getSemantics(find.byType(SelectField)),
        matchesSemantics(
          label: 'Kategorie',
          value: 'Gemüse',
          isButton: true,
          hasTapAction: true,
        ),
      );
    });
  });
}
