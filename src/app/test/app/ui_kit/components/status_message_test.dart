import 'package:app/app/ui_kit/components/status_message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump/pump_component.dart';

void main() {
  group('StatusMessage', () {
    testWidgets('tapping the action calls onAction', (tester) async {
      var actionCalls = 0;
      await pumpComponent(
        tester,
        StatusMessage(
          icon: Icons.shopping_cart,
          title: 'Einkaufsliste',
          actionLabel: 'Anlegen',
          onAction: () => actionCalls++,
        ),
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Anlegen'));

      expect(actionCalls, 1);
    });

    testWidgets('without an action no button is shown', (tester) async {
      await pumpComponent(
        tester,
        const StatusMessage(
          icon: Icons.shopping_cart,
          title: 'Einkaufsliste',
          hint: 'Kommt bald',
        ),
      );

      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
