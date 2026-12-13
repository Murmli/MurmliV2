import 'package:app/app/ui_kit/components/status_message.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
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
          icon: Symbols.shopping_cart_rounded,
          title: 'Einkaufsliste',
          actionLabel: 'Anlegen',
          onAction: () => actionCalls++,
        ),
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Anlegen'));

      expect(actionCalls, 1);
    });

    testWidgets('the action is 48 high', (tester) async {
      await pumpComponent(
        tester,
        StatusMessage(
          icon: Symbols.shopping_cart_rounded,
          title: 'Einkaufsliste',
          actionLabel: 'Anlegen',
          onAction: () {},
        ),
      );

      expect(tester.getSize(find.byType(FilledButton)).height, 48);
    });

    testWidgets('a short status message scrolls to its action', (tester) async {
      var actionCalls = 0;
      await pumpComponent(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 150,
            child: StatusMessage(
              icon: Symbols.shopping_cart_rounded,
              title: 'Einkaufsliste',
              hint: 'Kommt bald',
              actionLabel: 'Anlegen',
              onAction: () => actionCalls++,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byType(FilledButton));
      await tester.pump();
      await tester.tap(find.byType(FilledButton));

      expect(actionCalls, 1);
    });

    testWidgets('without an action no button is shown', (tester) async {
      await pumpComponent(
        tester,
        const StatusMessage(
          icon: Symbols.shopping_cart_rounded,
          title: 'Einkaufsliste',
          hint: 'Kommt bald',
        ),
      );

      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
