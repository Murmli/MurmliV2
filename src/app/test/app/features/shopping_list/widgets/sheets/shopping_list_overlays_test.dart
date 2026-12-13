import 'dart:async';

import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/widgets/screen/shopping_list_screen.dart';
import 'package:app/app/features/shopping_list/widgets/sheets/shopping_list_overlays.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final shoppingList = AppLocale.de.buildSync().shoppingList;

  Future<void> closeOverlays(WidgetTester tester) async {
    closeShoppingListOverlays(
      tester.element(find.byType(ShoppingListScreen, skipOffstage: false))
          as WidgetRef,
    );
    await tester.pumpAndSettle();
  }

  Future<int> storedItemCount(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final listId = container.read(openedShoppingListProvider).listId!;
    final items = await tester.runAsync(
      () => container.read(shoppingItemsProvider(listId).future),
    );
    return items!.length;
  }

  group('closeShoppingListOverlays', () {
    testWidgets('closes the item menu and keeps the list visible', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      await tester.tap(find.text('Joghurt'));
      await tester.pumpAndSettle();
      expect(find.text(shoppingList.item.edit), findsOneWidget);

      await closeOverlays(tester);

      expect(find.text(shoppingList.item.edit), findsNothing);
      expect(find.text('Joghurt'), findsOneWidget);
    });

    testWidgets('closes the editor together with its category sheet', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      await openShoppingItemEditorFromList(tester, 'Joghurt');
      await openCategorySheetFromEditor(tester);
      expect(find.text(shoppingList.editor.categorySheetTitle), findsOneWidget);

      await closeOverlays(tester);

      expect(find.text(shoppingList.editor.categorySheetTitle), findsNothing);
      expect(find.text(shoppingList.editor.title), findsNothing);
    });

    testWidgets('closes the cleanup confirmation without deleting anything', (
      tester,
    ) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: ['Eier'],
      );
      await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(shoppingList.menu.deleteAll));
      await tester.pumpAndSettle();
      expect(
        find.text(shoppingList.menu.deleteAllDialog.cancel),
        findsOneWidget,
      );

      await closeOverlays(tester);

      expect(find.text(shoppingList.menu.deleteAllDialog.cancel), findsNothing);
      expect(await storedItemCount(tester, container), 2);
    });

    testWidgets('leaves the Settings page above the list open', (tester) async {
      final container = await openShoppingListTab(tester);
      await createShoppingList(tester, container, 'Wocheneinkauf');
      unawaited(container.read(appRouterProvider).push(const SettingsRoute()));
      await tester.pumpAndSettle();

      await closeOverlays(tester);

      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets('leaves the create dialog open, which belongs to no list', (
      tester,
    ) async {
      await openShoppingListTab(tester);
      await tester.tap(find.text(shoppingList.lists.noList.create));
      await tester.pumpAndSettle();

      await closeOverlays(tester);

      expect(find.text(shoppingList.lists.createDialog.title), findsOneWidget);
    });
  });
}
