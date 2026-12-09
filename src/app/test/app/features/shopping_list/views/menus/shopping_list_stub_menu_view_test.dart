import 'package:app/app/features/shopping_list/views/menus/shopping_debug_menu_section.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_list_stub_menu_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/pump/pump_view.dart';

void main() {
  setUpAll(() async => AppLocale.en.build());
  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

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

    testWidgets('leaves out the cleanup and list sections', (tester) async {
      await pumpView(tester, ShoppingListStubMenuView(onOpenSettings: () {}));

      expect(find.text('AUFRÄUMEN'), findsNothing);
      expect(find.text('LISTE'), findsNothing);
      expect(find.text('ENTWICKLUNG'), findsNothing);
    });

    testWidgets('shows the given debug section', (tester) async {
      await pumpView(
        tester,
        ShoppingListStubMenuView(
          onOpenSettings: () {},
          debugSection: const ShoppingDebugMenuSection(),
        ),
      );

      expect(find.text('ENTWICKLUNG'), findsOneWidget);
    });

    testWidgets('shows the English texts', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      await pumpView(tester, ShoppingListStubMenuView(onOpenSettings: () {}));

      expect(find.text('Shopping list'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
    });
  });
}
