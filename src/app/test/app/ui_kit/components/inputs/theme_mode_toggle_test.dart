import 'package:app/app/ui_kit/components/inputs/theme_mode_toggle.dart';
import 'package:app/app/ui_kit/components/inputs/theme_mode_toggle_painter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

const _labels = {
  ThemeMode.light: 'Hell',
  ThemeMode.system: 'System',
  ThemeMode.dark: 'Dunkel',
};

void main() {
  late List<ThemeMode> changes;

  setUp(() => changes = []);

  Future<void> pumpToggle(
    WidgetTester tester, {
    ThemeMode value = ThemeMode.system,
    TextDirection textDirection = TextDirection.ltr,
  }) => pumpComponent(
    tester,
    Directionality(
      textDirection: textDirection,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ThemeModeToggle(
          value: value,
          onChanged: changes.add,
          lightLabel: _labels[ThemeMode.light]!,
          systemLabel: _labels[ThemeMode.system]!,
          darkLabel: _labels[ThemeMode.dark]!,
        ),
      ),
    ),
  );

  Offset pillThird(WidgetTester tester, int index) {
    final toggle = tester.getRect(find.byType(ThemeModeToggle));
    return Offset(
      toggle.left + toggle.width * (index * 2 + 1) / 6,
      toggle.top + 32,
    );
  }

  Future<TestGesture> dragFrom(
    WidgetTester tester,
    Offset start, {
    required double travelFraction,
  }) async {
    final travel = tester.getSize(find.byType(ThemeModeToggle)).width - 64;
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(Offset(travelFraction.sign * (kTouchSlop + 1), 0));
    await gesture.moveBy(Offset(travelFraction * travel, 0));
    await tester.pump();
    return gesture;
  }

  double thumbPosition(WidgetTester tester) => tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(ThemeModeToggle),
          matching: find.byType(CustomPaint),
        ),
      )
      .map((customPaint) => customPaint.painter)
      .whereType<ThemeModeTogglePainter>()
      .single
      .position;

  group('ThemeModeToggle', () {
    for (final (index, mode) in [(0, ThemeMode.light), (2, ThemeMode.dark)]) {
      testWidgets('a tap on pill third $index selects $mode', (tester) async {
        await pumpToggle(tester);

        await tester.tapAt(pillThird(tester, index));

        expect(changes, [mode]);
      });
    }

    testWidgets('a tap on the middle of the pill selects system', (
      tester,
    ) async {
      await pumpToggle(tester, value: ThemeMode.dark);

      await tester.tapAt(pillThird(tester, 1));

      expect(changes, [ThemeMode.system]);
    });

    testWidgets('in right to left the first third selects dark', (
      tester,
    ) async {
      await pumpToggle(tester, textDirection: TextDirection.rtl);

      await tester.tapAt(pillThird(tester, 0));

      expect(changes, [ThemeMode.dark]);
    });

    for (final mode in ThemeMode.values) {
      testWidgets('a tap on the label of $mode selects it', (tester) async {
        final current = mode == ThemeMode.light
            ? ThemeMode.dark
            : ThemeMode.light;
        await pumpToggle(tester, value: current);

        await tester.tap(find.text(_labels[mode]!));

        expect(changes, [mode]);
      });
    }

    testWidgets('a tap on the selected mode does not call onChanged', (
      tester,
    ) async {
      await pumpToggle(tester, value: ThemeMode.light);

      await tester.tapAt(pillThird(tester, 0));
      await tester.tap(find.text(_labels[ThemeMode.light]!));

      expect(changes, isEmpty);
    });

    testWidgets('a drag from light to the far end selects dark once and only '
        'on release', (tester) async {
      await pumpToggle(tester, value: ThemeMode.light);

      final gesture = await dragFrom(
        tester,
        pillThird(tester, 0),
        travelFraction: 1,
      );
      expect(changes, isEmpty);
      await gesture.up();

      expect(changes, [ThemeMode.dark]);
    });

    testWidgets('a drag released between two modes selects the nearest one', (
      tester,
    ) async {
      await pumpToggle(tester, value: ThemeMode.light);

      final gesture = await dragFrom(
        tester,
        pillThird(tester, 0),
        travelFraction: 0.3,
      );
      await gesture.up();

      expect(changes, [ThemeMode.system]);
    });

    testWidgets('in right to left a drag to the left moves from light towards '
        'dark', (tester) async {
      await pumpToggle(
        tester,
        value: ThemeMode.light,
        textDirection: TextDirection.rtl,
      );

      final gesture = await dragFrom(
        tester,
        pillThird(tester, 2),
        travelFraction: -1,
      );
      await gesture.up();

      expect(changes, [ThemeMode.dark]);
    });

    testWidgets('a drag released near the selected mode does not call '
        'onChanged and the thumb returns', (tester) async {
      await pumpToggle(tester, value: ThemeMode.light);

      final gesture = await dragFrom(
        tester,
        pillThird(tester, 0),
        travelFraction: 0.2,
      );
      await gesture.up();
      await tester.pumpAndSettle();

      expect(changes, isEmpty);
      expect(thumbPosition(tester), 0);
    });

    testWidgets('a drag released near another mode moves the thumb to it once '
        'the caller takes over the value', (tester) async {
      await pumpToggle(tester, value: ThemeMode.light);

      final gesture = await dragFrom(
        tester,
        pillThird(tester, 0),
        travelFraction: 0.8,
      );
      await gesture.up();
      await pumpToggle(tester, value: changes.single);
      await tester.pumpAndSettle();

      expect(thumbPosition(tester), 1);
    });

    testWidgets('the thumb follows the finger while dragging', (tester) async {
      await pumpToggle(tester, value: ThemeMode.light);

      final gesture = await dragFrom(
        tester,
        pillThird(tester, 0),
        travelFraction: 0.3,
      );

      expect(thumbPosition(tester), closeTo(0.3, 0.001));
      await gesture.up();
    });

    testWidgets('the screen reader gets no scroll action from the toggle', (
      tester,
    ) async {
      await pumpToggle(tester);

      expect(
        find.semantics.byAnyAction([
          SemanticsAction.scrollLeft,
          SemanticsAction.scrollRight,
        ]),
        findsNothing,
      );
    });

    testWidgets('the screen reader finds three options and only the selected '
        'one checked', (tester) async {
      await pumpToggle(tester, value: ThemeMode.dark);

      for (final mode in ThemeMode.values) {
        final isSelected = mode == ThemeMode.dark;
        expect(
          tester.getSemantics(find.bySemanticsLabel(_labels[mode]!)),
          matchesSemantics(
            label: _labels[mode],
            isInMutuallyExclusiveGroup: true,
            hasCheckedState: true,
            isChecked: isSelected,
            hasSelectedState: true,
            isSelected: isSelected,
            hasTapAction: true,
          ),
        );
      }
    });
  });
}
