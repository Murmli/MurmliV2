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
  });
}
