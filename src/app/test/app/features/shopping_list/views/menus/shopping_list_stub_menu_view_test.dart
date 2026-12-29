import 'package:app/app/features/shopping_list/views/menus/shopping_debug_menu_section.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_list_stub_menu_view.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/pump/pump_view.dart';

void main() {
  group('ShoppingListStubMenuView', () {
    testWidgets('shows the title and the settings entry and calls '
        'onOpenSettings once', (tester) async {
      var openedSettings = 0;
      await pumpView(
        tester,
        ShoppingListStubMenuView(onOpenSettings: () => openedSettings++),
      );

      expect(find.text('Einkaufsliste'), findsOneWidget);

      await tester.tap(find.text('Einstellungen'));

      expect(openedSettings, 1);
    });

    testWidgets('leaves out the list and remove sections', (tester) async {
      await pumpView(tester, ShoppingListStubMenuView(onOpenSettings: () {}));

      expect(find.text('Entfernen'), findsNothing);
      expect(find.text('Liste'), findsNothing);
      expect(find.text('Entwicklung'), findsNothing);
    });

    testWidgets('shows the given debug section', (tester) async {
      await pumpView(
        tester,
        ShoppingListStubMenuView(
          onOpenSettings: () {},
          debugSection: const ShoppingDebugMenuSection(),
        ),
      );

      expect(find.text('Entwicklung'), findsOneWidget);
    });
  });
}
