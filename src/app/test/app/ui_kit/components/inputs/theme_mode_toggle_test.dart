import 'package:app/app/ui_kit/components/inputs/theme_mode_toggle.dart';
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
