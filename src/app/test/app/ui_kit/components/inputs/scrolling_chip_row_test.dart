import 'package:app/app/ui_kit/components/inputs/scrolling_chip_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

Future<void> _pumpRow(
  WidgetTester tester, {
  required int chipCount,
  int? initiallyVisibleIndex,
}) async {
  await pumpComponent(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 200,
        child: ScrollingChipRow(
          initiallyVisibleIndex: initiallyVisibleIndex,
          children: [
            for (var index = 0; index < chipCount; index++)
              SizedBox(width: 60, height: 44, child: Text('$index')),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

bool _fadesEnd(WidgetTester tester) =>
    tester.widget<ShaderMask>(find.byType(ShaderMask)).blendMode ==
    BlendMode.dstIn;

void main() {
  group('ScrollingChipRow', () {
    testWidgets('fades the end while chips are hidden beyond it', (
      tester,
    ) async {
      await _pumpRow(tester, chipCount: 5);

      expect(_fadesEnd(tester), isTrue);
    });

    testWidgets('stops fading once scrolled to the end', (tester) async {
      await _pumpRow(tester, chipCount: 5);

      await tester.drag(find.text('0'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(_fadesEnd(tester), isFalse);
    });

    testWidgets('does not fade when every chip fits', (tester) async {
      await _pumpRow(tester, chipCount: 2);

      expect(_fadesEnd(tester), isFalse);
    });

    testWidgets('shows the initially visible chip after the first frame', (
      tester,
    ) async {
      await _pumpRow(tester, chipCount: 5, initiallyVisibleIndex: 4);

      final row = tester.getRect(find.byType(ScrollingChipRow));
      final chip = tester.getRect(find.text('4'));
      expect(chip.left, greaterThanOrEqualTo(row.left));
      expect(chip.right, lessThanOrEqualTo(row.right));
    });
  });
}
