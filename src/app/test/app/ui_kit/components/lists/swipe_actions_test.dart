import 'package:app/app/ui_kit/components/lists/swipe_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/haptics.dart';
import '../../../../helpers/pump/pump_component.dart';

const _rowKey = ValueKey<String>('row');
const _dragDistance = 500.0;

class _Host extends StatefulWidget {
  const _Host({required this.onDelete, this.onCheck, super.key});

  final Future<bool> Function() onDelete;
  final VoidCallback? onCheck;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool _hasRow = true;
  int _rebuildCount = 0;

  void rebuild() => setState(() => _rebuildCount++);

  void removeRow() => setState(() => _hasRow = false);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('rebuilds $_rebuildCount'),
      if (_hasRow)
        SwipeActions(
          onDelete: widget.onDelete,
          onCheck: widget.onCheck,
          checkLabel: widget.onCheck == null ? null : 'Check',
          child: const SizedBox(key: _rowKey, height: 60, width: 800),
        ),
    ],
  );
}

Future<GlobalKey<_HostState>> _pumpSwipe(
  WidgetTester tester, {
  required Future<bool> Function() onDelete,
  VoidCallback? onCheck,
  TextDirection textDirection = TextDirection.ltr,
}) async {
  final hostKey = GlobalKey<_HostState>();
  await pumpComponent(
    tester,
    Directionality(
      textDirection: textDirection,
      child: _Host(key: hostKey, onDelete: onDelete, onCheck: onCheck),
    ),
  );
  return hostKey;
}

Future<void> _drag(WidgetTester tester, double distance) async {
  await tester.drag(find.byKey(_rowKey), Offset(distance, 0));
  await tester.pumpAndSettle();
}

void main() {
  group('SwipeActions', () {
    testWidgets('dragging toward the line start under left-to-right text '
        'calls onDelete once', (tester) async {
      var deleteCount = 0;
      await _pumpSwipe(
        tester,
        onDelete: () async {
          deleteCount++;
          return true;
        },
      );

      await _drag(tester, -_dragDistance);

      expect(deleteCount, 1);
    });

    testWidgets('dragging toward the line start under right-to-left text '
        'calls onDelete once', (tester) async {
      var deleteCount = 0;
      await _pumpSwipe(
        tester,
        textDirection: TextDirection.rtl,
        onDelete: () async {
          deleteCount++;
          return true;
        },
      );

      await _drag(tester, _dragDistance);

      expect(deleteCount, 1);
    });

    testWidgets('without onCheck dragging toward the line end under '
        'left-to-right text calls nothing', (tester) async {
      var deleteCount = 0;
      await _pumpSwipe(
        tester,
        onDelete: () async {
          deleteCount++;
          return true;
        },
      );

      await _drag(tester, _dragDistance);

      expect(deleteCount, 0);
      expect(tester.getTopLeft(find.byKey(_rowKey)).dx, 0);
    });

    testWidgets('without onCheck dragging toward the line end under '
        'right-to-left text calls nothing', (tester) async {
      var deleteCount = 0;
      await _pumpSwipe(
        tester,
        textDirection: TextDirection.rtl,
        onDelete: () async {
          deleteCount++;
          return true;
        },
      );

      await _drag(tester, -_dragDistance);

      expect(deleteCount, 0);
    });

    testWidgets('dragging toward the line end calls onCheck once, deletes '
        'nothing and springs the row back', (tester) async {
      var checkCount = 0;
      var deleteCount = 0;
      await _pumpSwipe(
        tester,
        onCheck: () => checkCount++,
        onDelete: () async {
          deleteCount++;
          return true;
        },
      );

      await _drag(tester, _dragDistance);

      expect((checkCount, deleteCount), (1, 0));
      expect(find.byKey(_rowKey), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(_rowKey)).dx, 0);
    });

    testWidgets('dragging toward the line end under right-to-left text calls '
        'onCheck once', (tester) async {
      var checkCount = 0;
      await _pumpSwipe(
        tester,
        textDirection: TextDirection.rtl,
        onCheck: () => checkCount++,
        onDelete: () async => true,
      );

      await _drag(tester, -_dragDistance);

      expect(checkCount, 1);
    });

    testWidgets('with onCheck dragging toward the line start still deletes', (
      tester,
    ) async {
      var checkCount = 0;
      var deleteCount = 0;
      await _pumpSwipe(
        tester,
        onCheck: () => checkCount++,
        onDelete: () async {
          deleteCount++;
          return true;
        },
      );

      await _drag(tester, -_dragDistance);

      expect((checkCount, deleteCount), (0, 1));
    });

    testWidgets('onDelete returning false springs the row back into place', (
      tester,
    ) async {
      var deleteCount = 0;
      await _pumpSwipe(
        tester,
        onDelete: () async {
          deleteCount++;
          return false;
        },
      );

      await _drag(tester, -_dragDistance);

      expect(deleteCount, 1);
      expect(find.byKey(_rowKey), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(_rowKey)).dx, 0);
    });

    testWidgets('a data change arriving after a later unrelated rebuild '
        'raises no exception', (tester) async {
      final hostKey = await _pumpSwipe(tester, onDelete: () async => true);

      await _drag(tester, -_dragDistance);
      hostKey.currentState!.rebuild();
      await tester.pumpAndSettle();
      hostKey.currentState!.removeRow();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(_rowKey), findsNothing);
    });

    for (final (direction, distance) in [
      ('the line start', -_dragDistance),
      ('the line end', _dragDistance),
    ]) {
      testWidgets('dragging toward $direction past the threshold plays a '
          'medium impact once', (tester) async {
        final haptics = recordHaptics(tester);
        await _pumpSwipe(tester, onCheck: () {}, onDelete: () async => false);

        await _drag(tester, distance);

        expect(haptics, ['HapticFeedbackType.mediumImpact']);
      });
    }

    testWidgets('carries no semantic action of its own', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpSwipe(tester, onCheck: () {}, onDelete: () async => true);

      final data = tester.getSemantics(find.byKey(_rowKey)).getSemanticsData();

      expect(data.customSemanticsActionIds, isEmpty);
      handle.dispose();
    });
  });
}
