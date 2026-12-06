import 'package:app/app/ui_kit/components/motion/diff_sliver_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _rowHeight = 48.0;
const _shortDuration = Duration(milliseconds: 200);

typedef _Item = ({String id, String label});

class _TestRow extends StatelessWidget {
  const _TestRow({required this.item, required this.onTap});

  final _Item item;
  final void Function(String id) onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'row ${item.label}',
    container: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(item.id),
      child: SizedBox(height: _rowHeight, child: Text(item.label)),
    ),
  );
}

List<_Item> _items(Iterable<String> ids) => [
  for (final id in ids) (id: id, label: id),
];

Future<void> _pumpList(
  WidgetTester tester,
  List<_Item> items, {
  void Function(String id)? onTap,
  _Item Function(_Item removedItem)? latestItemOf,
}) => pumpComponent(
  tester,
  CustomScrollView(
    slivers: [
      DiffSliverList<_Item>(
        items: items,
        idOf: (item) => item.id,
        latestItemOf: latestItemOf,
        itemBuilder: (context, item, index) =>
            _TestRow(item: item, onTap: onTap ?? (_) {}),
      ),
    ],
  ),
);

double _topOf(WidgetTester tester, String label) =>
    tester.getTopLeft(find.text(label)).dy;

double _extentOf(WidgetTester tester, String label) => tester
    .getSize(
      find.ancestor(
        of: find.text(label),
        matching: find.byType(SizeTransition),
      ),
    )
    .height;

void main() {
  group('DiffSliverList', () {
    testWidgets(
      'first build shows every row at its final size without animating',
      (tester) async {
        await _pumpList(tester, _items(['a', 'b', 'c']));

        expect(_topOf(tester, 'c'), 2 * _rowHeight);
        expect(_extentOf(tester, 'a'), _rowHeight);
        expect(tester.hasRunningAnimations, isFalse);
      },
    );

    testWidgets('removal keeps the exiting row partly visible, then drops it', (
      tester,
    ) async {
      await _pumpList(tester, _items(['a', 'b', 'c']));

      await _pumpList(tester, _items(['a', 'c']));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('b'), findsOneWidget);
      expect(_extentOf(tester, 'b'), inExclusiveRange(0, _rowHeight));
      expect(_topOf(tester, 'c'), inExclusiveRange(_rowHeight, 2 * _rowHeight));

      await tester.pump(_shortDuration);
      await tester.pump();

      expect(find.text('b'), findsNothing);
      expect(_topOf(tester, 'c'), _rowHeight);
    });

    testWidgets('insertion grows the new row to its full size', (tester) async {
      await _pumpList(tester, _items(['a', 'c']));

      await _pumpList(tester, _items(['a', 'b', 'c']));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(_extentOf(tester, 'b'), inExclusiveRange(0, _rowHeight));
      expect(_topOf(tester, 'c'), inExclusiveRange(_rowHeight, 2 * _rowHeight));

      await tester.pump(_shortDuration);

      expect(_extentOf(tester, 'b'), _rowHeight);
      expect(_topOf(tester, 'c'), 2 * _rowHeight);
    });

    testWidgets(
      'removal and insertion apply in one frame under reduced motion',
      (tester) async {
        disableAnimations(tester);
        await _pumpList(tester, _items(['a', 'b', 'c']));

        await _pumpList(tester, _items(['a', 'c']));
        await tester.pump();

        expect(_topOf(tester, 'c'), _rowHeight);

        await _pumpList(tester, _items(['a', 'b', 'c']));
        await tester.pump();

        expect(_extentOf(tester, 'b'), _rowHeight);
        expect(_topOf(tester, 'c'), 2 * _rowHeight);
      },
    );

    testWidgets(
      'a tap on an exiting row reaches no callback and no semantics',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final tappedIds = <String>[];
        await _pumpList(tester, _items(['a', 'b', 'c']), onTap: tappedIds.add);
        final cornerOfLastRow =
            tester.getTopLeft(find.text('c')) + const Offset(4, 4);
        await tester.tapAt(cornerOfLastRow);
        expect(tappedIds, ['c']);
        expect(find.semantics.byLabel(RegExp('row c')), findsOneWidget);

        await _pumpList(tester, _items(['a', 'b']), onTap: tappedIds.add);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tapAt(cornerOfLastRow);

        expect(find.text('c'), findsOneWidget);
        expect(tappedIds, ['c']);
        expect(find.semantics.byLabel(RegExp('row c')), findsNothing);
        semantics.dispose();
      },
    );

    testWidgets('the exiting row shows the latest version of its item', (
      tester,
    ) async {
      await _pumpList(
        tester,
        _items(['a', 'b']),
        latestItemOf: (removed) => (id: removed.id, label: '${removed.id} now'),
      );

      await _pumpList(
        tester,
        _items(['a']),
        latestItemOf: (removed) => (id: removed.id, label: '${removed.id} now'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('b now'), findsOneWidget);
      expect(find.text('b'), findsNothing);
    });

    testWidgets(
      'more than 24 operations in one update are final after one frame',
      (tester) async {
        await _pumpList(
          tester,
          _items([for (var index = 0; index < 30; index++) 'row$index']),
        );

        await _pumpList(
          tester,
          _items([for (var index = 25; index < 30; index++) 'row$index']),
        );
        await tester.pump();

        expect(_topOf(tester, 'row25'), 0);
        expect(_topOf(tester, 'row29'), 4 * _rowHeight);
      },
    );

    testWidgets(
      'a second removal while the first exit runs keeps every id once in order',
      (tester) async {
        await _pumpList(tester, _items(['a', 'b', 'c', 'd', 'e']));

        await _pumpList(tester, _items(['a', 'c', 'd', 'e']));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await _pumpList(tester, _items(['a', 'c', 'e']));
        await tester.pumpAndSettle();

        for (final (index, label) in ['a', 'c', 'e'].indexed) {
          expect(find.text(label), findsOneWidget);
          expect(_topOf(tester, label), index * _rowHeight);
        }
        expect(find.text('b'), findsNothing);
        expect(find.text('d'), findsNothing);
      },
    );

    testWidgets('a reorder ends in the new order with every id once', (
      tester,
    ) async {
      await _pumpList(tester, _items(['a', 'b', 'c']));

      await _pumpList(tester, _items(['c', 'a', 'b']));
      await tester.pumpAndSettle();

      for (final (index, label) in ['c', 'a', 'b'].indexed) {
        expect(find.text(label), findsOneWidget);
        expect(_topOf(tester, label), index * _rowHeight);
      }
    });

    testWidgets(
      'a content change without an id change rebuilds the row without animating',
      (tester) async {
        await _pumpList(tester, _items(['a', 'b']));

        await _pumpList(tester, [
          (id: 'a', label: 'a changed'),
          (id: 'b', label: 'b'),
        ]);
        await tester.pump();

        expect(find.text('a changed'), findsOneWidget);
        expect(tester.hasRunningAnimations, isFalse);
      },
    );
  });
}
