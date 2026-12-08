import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump/pump_component.dart';

void main() {
  group('RoundIconButton', () {
    testWidgets('tapping the button calls onPressed', (tester) async {
      var tapCount = 0;
      await pumpComponent(
        tester,
        RoundIconButton(
          icon: Icons.settings,
          tooltip: 'Settings',
          onPressed: () => tapCount++,
        ),
      );

      await tester.tap(find.byType(RoundIconButton));
      await tester.pump();

      expect(tapCount, 1);
    });

    testWidgets('a button without onPressed ignores taps and is disabled', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const RoundIconButton(icon: Icons.arrow_upward, tooltip: 'Nach oben'),
      );

      await tester.tap(find.byType(RoundIconButton), warnIfMissed: false);
      await tester.pump();

      expect(
        tester.getSemantics(find.byType(IconButton)),
        isSemantics(
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          tooltip: 'Nach oben',
        ),
      );
      handle.dispose();
    });
  });
}
