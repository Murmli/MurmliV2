import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump/pump_component.dart';

Color? _fillOf(IconButton button, Set<WidgetState> states) =>
    button.style?.backgroundColor?.resolve(states);

void main() {
  group('RoundIconButton', () {
    for (final variant in RoundIconButtonVariant.values) {
      testWidgets('${variant.name} paints no fill outside the button style', (
        tester,
      ) async {
        await pumpComponent(
          tester,
          RoundIconButton(
            icon: Icons.settings,
            tooltip: 'Settings',
            variant: variant,
            onPressed: () {},
          ),
        );

        final decoration =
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

        expect(decoration.color, isNull);
      });

      testWidgets('${variant.name} keeps its fill when disabled', (
        tester,
      ) async {
        await pumpComponent(
          tester,
          RoundIconButton(
            icon: Icons.settings,
            tooltip: 'Settings',
            variant: variant,
          ),
        );

        final button = tester.widget<IconButton>(find.byType(IconButton));
        final expectedFill = switch (variant) {
          RoundIconButtonVariant.elevated => AppColors.light.surface,
          RoundIconButtonVariant.tonal => AppColors.light.primarySoft,
          RoundIconButtonVariant.plain ||
          RoundIconButtonVariant.plainSmallIcon => null,
        };

        expect(_fillOf(button, const {}), expectedFill);
        expect(_fillOf(button, const {WidgetState.disabled}), expectedFill);
      });
    }

    testWidgets('a button without onPressed paints its icon in inkTertiary', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        const RoundIconButton(icon: Icons.arrow_upward, tooltip: 'Nach oben'),
      );

      expect(
        IconTheme.of(tester.element(find.byIcon(Icons.arrow_upward))).color,
        AppColors.light.inkTertiary,
      );
    });
  });
}
