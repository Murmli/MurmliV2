import 'package:app/app/ui_kit/components/motion/diff_sliver_list.dart';
import 'package:app/app/ui_kit/components/motion/reveal_transition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _rowHeight = 48.0;
const _mediumDuration = Duration(milliseconds: 300);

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
        matching: find.byType(RevealTransition),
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

      await tester.pump(_mediumDuration);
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

      await tester.pump(_mediumDuration);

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

    for (final (description, steps) in const [
      (
        'a,b,c then b,c then b,a,c',
        [
          ['a', 'b', 'c'],
          ['b', 'c'],
          ['b', 'a', 'c'],
        ],
      ),
      (
        'a,b,c then c,a,b then b,c,a',
        [
          ['a', 'b', 'c'],
          ['c', 'a', 'b'],
          ['b', 'c', 'a'],
        ],
      ),
      (
        'a,b,c then b,c then c,b',
        [
          ['a', 'b', 'c'],
          ['b', 'c'],
          ['c', 'b'],
        ],
      ),
    ]) {
      testWidgets(
        'quick updates $description end with every id once in the new order',
        (tester) async {
          await _pumpList(tester, _items(steps.first));
          for (final step in steps.skip(1)) {
            await _pumpList(tester, _items(step));
            await tester.pump(const Duration(milliseconds: 60));
            expect(tester.takeException(), isNull);
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          for (final (index, label) in steps.last.indexed) {
            expect(find.text(label), findsOneWidget);
            expect(_topOf(tester, label), index * _rowHeight);
          }
          for (final id in steps.first.where(
            (id) => !steps.last.contains(id),
          )) {
            expect(find.text(id), findsNothing);
          }
        },
      );
    }

    for (final order in const [
      ['c', 'a', 'b'],
      ['b', 'c', 'a'],
    ]) {
      testWidgets(
        'a reorder to ${order.join(',')} lands in the next frame without animating',
        (tester) async {
          await _pumpList(tester, _items(['a', 'b', 'c']));

          await _pumpList(tester, _items(order));
          await tester.pump();

          for (final (index, label) in order.indexed) {
            expect(find.text(label), findsOneWidget);
            expect(_topOf(tester, label), index * _rowHeight);
          }
          expect(tester.hasRunningAnimations, isFalse);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'an id that returns after its exit finished animates in again',
      (tester) async {
        await _pumpList(tester, _items(['a', 'b', 'c']));
        await _pumpList(tester, _items(['b', 'c']));
        await tester.pumpAndSettle();

        await _pumpList(tester, _items(['a', 'b', 'c']));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          _extentOf(tester, 'a'),
          allOf(greaterThan(0), lessThan(_rowHeight)),
        );
      },
    );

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
