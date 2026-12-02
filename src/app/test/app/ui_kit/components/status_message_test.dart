import 'package:app/app/ui_kit/components/status_message.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, StatusMessage message) =>
    tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: message),
      ),
    );

void main() {
  group('StatusMessage', () {
    testWidgets('tapping the action calls onAction', (tester) async {
      var actionCalls = 0;
      await _pump(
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
      await _pump(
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
