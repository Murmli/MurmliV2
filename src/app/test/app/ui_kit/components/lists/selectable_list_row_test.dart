import 'package:app/app/ui_kit/components/lists/selectable_list_row.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

Future<void> _pumpRow(
  WidgetTester tester, {
  bool isSelected = false,
  VoidCallback? onTap,
  String? semanticsValue,
}) => pumpComponent(
  tester,
  SelectableListRow(
    title: 'Wocheneinkauf',
    isSelected: isSelected,
    onTap: onTap ?? () {},
    semanticsValue: semanticsValue,
  ),
);

void main() {
  group('SelectableListRow', () {
    testWidgets('tapping the row calls onTap once', (tester) async {
      var tapCount = 0;
      await _pumpRow(tester, onTap: () => tapCount++);

      await tester.tap(find.text('Wocheneinkauf'));

      expect(tapCount, 1);
    });

    testWidgets('announces the icon of the title with the row', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        SelectableListRow(
          title: 'Wocheneinkauf ' * 10,
          titleIcon: Symbols.group_rounded,
          titleIconLabel: 'geteilt',
          isSelected: false,
          onTap: () {},
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getSemantics(find.byType(SelectableListRow)).label,
        contains('geteilt'),
      );
      semanticsHandle.dispose();
    });

    for (final isSelected in [true, false]) {
      testWidgets('announces the row as a button with its value and selected '
          '$isSelected', (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        await _pumpRow(
          tester,
          isSelected: isSelected,
          semanticsValue: '3 offen',
        );

        expect(
          tester.getSemantics(find.byType(SelectableListRow)),
          isSemantics(
            label: 'Wocheneinkauf',
            value: '3 offen',
            isButton: true,
            hasSelectedState: true,
            isSelected: isSelected,
          ),
        );
        semanticsHandle.dispose();
      });
    }
  });
}
