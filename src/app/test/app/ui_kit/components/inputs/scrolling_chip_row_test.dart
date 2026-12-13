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

// The start fade wraps the end fade, so the outer mask is the start's.
bool _fades(WidgetTester tester, {required bool atStart}) {
  final masks = tester.widgetList<ShaderMask>(find.byType(ShaderMask));
  final mask = atStart ? masks.first : masks.last;
  return mask.blendMode == BlendMode.dstIn;
}

bool _fadesStart(WidgetTester tester) => _fades(tester, atStart: true);

bool _fadesEnd(WidgetTester tester) => _fades(tester, atStart: false);

void main() {
  group('ScrollingChipRow', () {
    testWidgets('at the start fades only the end while chips are hidden '
        'beyond it', (tester) async {
      await _pumpRow(tester, chipCount: 5);

      expect((_fadesStart(tester), _fadesEnd(tester)), (false, true));
    });

    testWidgets('fades both edges while chips are hidden on both sides', (
      tester,
    ) async {
      await _pumpRow(tester, chipCount: 8);

      await tester.drag(find.text('0'), const Offset(-100, 0));
      await tester.pumpAndSettle();

      expect((_fadesStart(tester), _fadesEnd(tester)), (true, true));
    });

    testWidgets('scrolled to the end fades only the start', (tester) async {
      await _pumpRow(tester, chipCount: 5);

      await tester.drag(find.text('0'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect((_fadesStart(tester), _fadesEnd(tester)), (true, false));
    });

    testWidgets('does not fade when every chip fits', (tester) async {
      await _pumpRow(tester, chipCount: 2);

      expect((_fadesStart(tester), _fadesEnd(tester)), (false, false));
    });

    testWidgets('fades the start once the initially visible chip scrolled '
        'chips past it', (tester) async {
      await _pumpRow(tester, chipCount: 5, initiallyVisibleIndex: 4);
      await tester.pumpAndSettle();

      expect(_fadesStart(tester), isTrue);
    });

    testWidgets('stays at the start when the initially visible chip already '
        'shows there', (tester) async {
      await _pumpRow(tester, chipCount: 5, initiallyVisibleIndex: 2);
      await tester.pumpAndSettle();

      expect((_fadesStart(tester), _fadesEnd(tester)), (false, true));
      expect(
        tester.getRect(find.text('0')).left,
        tester.getRect(find.byType(ScrollingChipRow)).left,
      );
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

    testWidgets('showing the initially visible chip leaves an enclosing '
        'vertical scroll view where it is', (tester) async {
      final verticalController = ScrollController();
      addTearDown(verticalController.dispose);
      await pumpComponent(
        tester,
        SingleChildScrollView(
          controller: verticalController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 900),
              SizedBox(
                width: 200,
                child: ScrollingChipRow(
                  initiallyVisibleIndex: 4,
                  children: [
                    for (var index = 0; index < 5; index++)
                      SizedBox(width: 60, height: 44, child: Text('$index')),
                  ],
                ),
              ),
              const SizedBox(height: 900),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final row = tester.getRect(find.byType(ScrollingChipRow));
      final chip = tester.getRect(find.text('4'));
      expect(chip.left, greaterThanOrEqualTo(row.left));
      expect(chip.right, lessThanOrEqualTo(row.right));
      expect(verticalController.offset, 0);
    });
  });
}
