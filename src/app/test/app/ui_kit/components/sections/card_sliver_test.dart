import 'package:app/app/ui_kit/components/sections/card_sliver.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

const _headerHeight = 50.0;
const _rowHeight = 48.0;

Finder _row(int index) => find.byKey(ValueKey(index));

Future<void> _pumpCard(
  WidgetTester tester, {
  required int rowCount,
  required ValueChanged<int> onRowTap,
}) => pumpComponent(
  tester,
  CustomScrollView(
    slivers: [
      const PinnedHeaderSliver(
        child: ColoredBox(
          color: Colors.white,
          child: SizedBox(height: _headerHeight, width: double.infinity),
        ),
      ),
      CardSliver(
        variant: CardSliverVariant.elevated,
        inset: CardSliverInset.flush,
        sliver: SliverList.builder(
          itemCount: rowCount,
          itemBuilder: (context, index) => InkWell(
            key: ValueKey(index),
            onTap: () => onRowTap(index),
            child: const SizedBox(height: _rowHeight),
          ),
        ),
      ),
    ],
  ),
);

void main() {
  group('CardSliver', () {
    testWidgets('at rest the first and the last row are cut at the round '
        'corners of the card', (tester) async {
      final tappedRows = <int>[];
      await _pumpCard(tester, rowCount: 3, onRowTap: tappedRows.add);
      final card = tester
          .getRect(_row(0))
          .expandToInclude(tester.getRect(_row(2)))
          .deflate(1);

      for (final corner in [
        card.topLeft,
        card.topRight,
        card.bottomLeft,
        card.bottomRight,
      ]) {
        await tester.tapAt(corner);
      }
      expect(tappedRows, isEmpty);

      await tester.tap(_row(0));
      await tester.tap(_row(2));
      expect(tappedRows, [0, 2]);
    });

    testWidgets('scrolled under a pinned header the row directly below the '
        'header is not cut', (tester) async {
      final tappedRows = <int>[];
      await _pumpCard(tester, rowCount: 60, onRowTap: tappedRows.add);
      tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .jumpTo(2 * _rowHeight + 10);
      await tester.pump();

      await tester.tapAt(
        tester.getTopLeft(find.byType(CustomScrollView)) +
            const Offset(1, _headerHeight + 1),
      );

      expect(tappedRows, [2]);
    });
  });
}
