import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final tabTitle = translations.home.tabs.shoppingList.title;

  Finder inHeader(Finder finder) =>
      find.descendant(of: find.byType(HomeHeader), matching: finder);

  group('ShoppingListHeader', () {
    testWidgets('while loading it shows the tab title without a subtitle', (
      tester,
    ) async {
      await openShoppingListTab(tester, firstSyncCompleted: false);

      expect(inHeader(find.text(tabTitle)), findsOneWidget);
      expect(inHeader(find.textContaining('offen')), findsNothing);
      expect(find.byTooltip(shoppingList.menu.tooltip), findsOneWidget);
    });

    testWidgets('without a list it shows the tab title without a subtitle', (
      tester,
    ) async {
      await openShoppingListTab(tester);

      expect(inHeader(find.text(tabTitle)), findsOneWidget);
      expect(inHeader(find.textContaining('offen')), findsNothing);
      expect(find.byTooltip(shoppingList.menu.tooltip), findsOneWidget);
    });

    testWidgets('an opened list shows its name and its open item count', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: ['Eier'],
      );

      expect(inHeader(find.text('Wocheneinkauf')), findsOneWidget);
      expect(inHeader(find.text(shoppingList.openItemCount(n: 2))), findsOne);
      expect(inHeader(find.text(tabTitle)), findsNothing);
    });

    testWidgets('an unnamed list shows the default name', (tester) async {
      final container = await openShoppingListTab(tester);
      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => database
            .into(database.shoppingLists)
            .insert(ShoppingListsCompanion.insert(id: 'unnamed', name: '')),
      );
      await tester.pumpAndSettle();

      expect(inHeader(find.text(shoppingList.defaultName)), findsOneWidget);
    });

    testWidgets('a list with only checked items shows nothing open', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: [],
        checkedNames: ['Eier'],
      );

      expect(inHeader(find.text(shoppingList.openItemCount(n: 0))), findsOne);
    });

    testWidgets('tapping the options button opens the options menu', (
      tester,
    ) async {
      await openShoppingListTab(tester);

      await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
      await tester.pumpAndSettle();

      expect(find.text(translations.settings.title), findsOneWidget);
    });
  });
}
