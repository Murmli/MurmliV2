import 'package:app/app/ui_kit/components/notices/countdown_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _delay = Duration(milliseconds: 500);
const _duration = Duration(seconds: 4);

Future<void> _pumpBar(WidgetTester tester) => pumpComponent(
  tester,
  const CountdownBar(duration: _duration, delay: _delay),
);

double _barWidth(WidgetTester tester) => tester
    .getSize(
      find.descendant(
        of: find.byType(CountdownBar),
        matching: find.byType(DecoratedBox),
      ),
    )
    .width;

void main() {
  group('CountdownBar', () {
    testWidgets('shrinks from the full width to nothing over its delay and '
        'duration', (tester) async {
      await _pumpBar(tester);
      final startWidth = _barWidth(tester);

      await tester.pump(_delay + _duration);

      expect(startWidth, greaterThan(0));
      expect(_barWidth(tester), 0);
    });

    testWidgets('runs no ticker while animations are disabled', (tester) async {
      disableAnimations(tester);
      await _pumpBar(tester);

      await tester.pump();

      expect(tester.binding.transientCallbackCount, 0);
    });
  });
}
