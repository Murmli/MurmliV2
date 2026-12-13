import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump/pump_component.dart';

ShapeDecoration _decorationOf(WidgetTester tester) =>
    tester
            .widget<DecoratedBox>(
              find
                  .descendant(
                    of: find.byType(RoundIconButton),
                    matching: find.byWidgetPredicate(
                      (widget) =>
                          widget is DecoratedBox &&
                          widget.decoration is ShapeDecoration,
                    ),
                  )
                  .first,
            )
            .decoration
        as ShapeDecoration;

void main() {
  group('RoundIconButton', () {
    for (final variant in RoundIconButtonVariant.values) {
      testWidgets('${variant.name} paints no fill outside the button style', (
        tester,
      ) async {
        await pumpComponent(
          tester,
          RoundIconButton(
            icon: Symbols.settings_rounded,
            tooltip: 'Settings',
            variant: variant,
            onPressed: () {},
          ),
        );

        expect(_decorationOf(tester).color, isNull);
      });
    }

    testWidgets('a plain button takes a 48 px square for layout and taps', (
      tester,
    ) async {
      var pressCount = 0;
      await pumpComponent(
        tester,
        Center(
          child: RoundIconButton(
            icon: Symbols.settings_rounded,
            tooltip: 'Settings',
            variant: RoundIconButtonVariant.plain,
            onPressed: () => pressCount++,
          ),
        ),
      );
      final button = find.byType(RoundIconButton);

      await tester.tapAt(tester.getCenter(button) + const Offset(23, 0));

      expect(
        tester.getSize(button),
        const Size.square(kMinInteractiveDimension),
      );
      expect(pressCount, 1);
    });

    testWidgets('a button without onPressed paints its icon in inkTertiary', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        const RoundIconButton(
          icon: Symbols.arrow_upward_rounded,
          tooltip: 'Nach oben',
        ),
      );

      expect(
        IconTheme.of(tester.element(find.byIcon(Symbols.arrow_upward_rounded)))
            .color,
        AppColors.light.inkTertiary,
      );
    });
  });
}
