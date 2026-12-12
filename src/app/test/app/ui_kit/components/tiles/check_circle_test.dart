import 'package:app/app/ui_kit/components/tiles/check_circle.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

Widget _circle({bool isChecked = false}) =>
    Center(child: CheckCircle(isChecked: isChecked));

double _checkOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find
          .ancestor(
            of: find.byIcon(Symbols.check_rounded),
            matching: find.byType(FadeTransition),
          )
          .first,
    )
    .opacity
    .value;

void main() {
  group('CheckCircle', () {
    testWidgets('unchecked hides the check', (tester) async {
      await pumpComponent(tester, _circle());

      expect(_checkOpacity(tester), 0);
    });

    testWidgets('checked shows the check', (tester) async {
      await pumpComponent(tester, _circle(isChecked: true));
      await tester.pumpAndSettle();

      expect(_checkOpacity(tester), 1);
    });

    testWidgets('checking fades the check in while the change runs', (
      tester,
    ) async {
      await pumpComponent(tester, _circle());
      await pumpComponent(tester, _circle(isChecked: true));
      await tester.pump(const Duration(milliseconds: 50));

      expect(_checkOpacity(tester), allOf(greaterThan(0), lessThan(1)));
    });

    testWidgets('checking shows the check in the same frame under reduced '
        'motion', (tester) async {
      disableAnimations(tester);
      await pumpComponent(tester, _circle());
      await pumpComponent(tester, _circle(isChecked: true));
      await tester.pump();

      expect(_checkOpacity(tester), 1);
    });

    testWidgets('adds no semantics node of its own', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        Semantics(container: true, label: 'Milk', child: _circle()),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Milk')).childrenCount,
        0,
      );

      handle.dispose();
    });
  });
}
