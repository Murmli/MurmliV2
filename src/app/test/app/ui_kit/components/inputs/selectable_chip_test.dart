import 'package:app/app/ui_kit/components/inputs/selectable_chip.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

Widget _chip({
  required bool isSelected,
  VoidCallback? onTap,
  String? semanticsLabel,
  String label = 'kg',
}) => Align(
  alignment: Alignment.topLeft,
  child: SelectableChip(
    label: label,
    isSelected: isSelected,
    onTap: onTap ?? () {},
    semanticsLabel: semanticsLabel,
  ),
);

Color? _fill(WidgetTester tester) => tester
    .widget<Material>(
      find.descendant(
        of: find.byType(SelectableChip),
        matching: find.byType(Material),
      ),
    )
    .color;

void main() {
  group('SelectableChip', () {
    for (final isSelected in [false, true]) {
      testWidgets('a tap calls onTap once while isSelected is $isSelected', (
        tester,
      ) async {
        var taps = 0;
        await pumpComponent(
          tester,
          _chip(isSelected: isSelected, onTap: () => taps++),
        );

        await tester.tap(find.byType(SelectableChip));

        expect(taps, 1);
      });
    }

    testWidgets('a single letter chip is at least 48 wide with the letter '
        'centered', (tester) async {
      await pumpComponent(tester, _chip(isSelected: false, label: 'l'));

      final chip = tester.getRect(find.byType(SelectableChip));
      expect(chip.width, greaterThanOrEqualTo(48));
      expect(tester.getCenter(find.text('l')).dx, closeTo(chip.center.dx, 1));
    });

    testWidgets('the screen reader reads the written out unit as a selected '
        'button', (tester) async {
      await pumpComponent(
        tester,
        _chip(isSelected: true, semanticsLabel: 'Kilogramm'),
      );

      expect(
        tester.getSemantics(find.byType(SelectableChip)),
        matchesSemantics(
          label: 'Kilogramm',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('an unselected chip reports selected as false', (tester) async {
      await pumpComponent(tester, _chip(isSelected: false));

      expect(
        tester.getSemantics(find.byType(SelectableChip)),
        matchesSemantics(
          label: 'kg',
          isButton: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('selecting fades the fill in over time', (tester) async {
      await pumpComponent(tester, _chip(isSelected: false));
      await pumpComponent(tester, _chip(isSelected: true));
      await tester.pump(const Duration(milliseconds: 20));

      expect(_fill(tester), isNot(AppColors.light.primarySoft));
      expect(_fill(tester), isNot(AppColors.light.surface));

      await tester.pumpAndSettle();

      expect(_fill(tester), AppColors.light.primarySoft);
    });

    testWidgets('selecting switches the fill at once under reduced motion', (
      tester,
    ) async {
      disableAnimations(tester);
      await pumpComponent(tester, _chip(isSelected: false));
      await pumpComponent(tester, _chip(isSelected: true));
      await tester.pump();

      expect(_fill(tester), AppColors.light.primarySoft);
    });
  });
}
