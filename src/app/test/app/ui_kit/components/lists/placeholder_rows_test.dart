import 'package:app/app/ui_kit/components/lists/placeholder_rows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _partOfHalfCycle = Duration(milliseconds: 350);

Future<void> _pumpRows(WidgetTester tester, {bool isAnimated = true}) =>
    pumpComponent(tester, PlaceholderRows(count: 1, isAnimated: isAnimated));

double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find.descendant(
        of: find.byType(PlaceholderRows),
        matching: find.byType(FadeTransition),
      ),
    )
    .opacity
    .value;

void main() {
  group('PlaceholderRows', () {
    testWidgets('animated dims its rows during the first half cycle', (
      tester,
    ) async {
      await _pumpRows(tester);
      final startOpacity = _opacity(tester);

      await tester.pump(_partOfHalfCycle);

      expect(startOpacity, 1);
      expect(_opacity(tester), inExclusiveRange(0, 1));
    });

    testWidgets('under reduced motion runs no ticker and stays opaque', (
      tester,
    ) async {
      disableAnimations(tester);
      await _pumpRows(tester);

      await tester.pump(_partOfHalfCycle);

      expect(tester.binding.transientCallbackCount, 0);
      expect(_opacity(tester), 1);
    });

    testWidgets('no longer animated in the middle of a pulse stops opaque', (
      tester,
    ) async {
      await _pumpRows(tester);
      await tester.pump(_partOfHalfCycle);
      final dimmedOpacity = _opacity(tester);

      await _pumpRows(tester, isAnimated: false);
      await tester.pump(_partOfHalfCycle);

      expect(dimmedOpacity, lessThan(1));
      expect(tester.binding.transientCallbackCount, 0);
      expect(_opacity(tester), 1);
    });

    testWidgets('animated after standing still starts to pulse', (
      tester,
    ) async {
      await _pumpRows(tester, isAnimated: false);
      await tester.pump(_partOfHalfCycle);
      final stillOpacity = _opacity(tester);

      await _pumpRows(tester);
      await tester.pump(_partOfHalfCycle);

      expect(stillOpacity, 1);
      expect(_opacity(tester), inExclusiveRange(0, 1));
    });
  });
}
