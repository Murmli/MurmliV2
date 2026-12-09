import 'dart:async';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/shopping_list_screen_state_provider.dart';
import 'package:app/app/features/shopping_list/shopping_category_order_page.dart';
import 'package:app/app/features/shopping_list/widgets/sheets/open_shopping_list_menu.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final menu = shoppingList.menu;

  Future<void> openMenu(WidgetTester tester) async {
    final (context, ref) = shoppingListScreenContext(tester);
    unawaited(openShoppingListMenu(context, ref));
    await tester.pumpAndSettle();
  }

  Future<List<String>> storedNames(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final listId = container.read(openedShoppingListProvider).listId!;
    final items = await tester.runAsync(
      () => container.read(shoppingItemsProvider(listId).future),
    );
    return [for (final item in items!) item.name];
  }

  String openedListName(ProviderContainer container) => (container.read(
    shoppingListScreenStateProvider,
  ) as ShoppingListScreenOpened).name;

  group('openShoppingListMenu', () {
    testWidgets('an own list offers all six entries', (tester) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: ['Eier'],
      );

      await openMenu(tester);

      for (final title in [
        menu.deleteChecked,
        menu.deleteAll,
        menu.sortCategories,
        menu.rename,
        menu.deleteList,
        translations.settings.title,
      ]) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
    });

    testWidgets(
      'a list the account is only a member of offers no delete entry',
      (tester) async {
        final container = await openShoppingListTab(tester);
        final listId = await createShoppingList(
          tester,
          container,
          'Wocheneinkauf',
        );
        final database = container.read(appDatabaseProvider);
        await tester.runAsync(
          () => database
              .into(database.syncMembers)
              .insert(
                SyncMembersCompanion.insert(
                  scopeId: listId,
                  memberId: 'own-member',
                  name: 'Me',
                  role: 'member',
                  state: 'active',
                  isOwn: true,
                ),
              ),
        );
        await tester.pumpAndSettle();

        await openMenu(tester);

        expect(find.text(menu.rename), findsOneWidget);
        expect(find.text(menu.deleteList), findsNothing);
      },
    );

    testWidgets(
      'deleting the checked items closes the menu, confirms and keeps the open items',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: ['Eier'],
        );
        await openMenu(tester);

        await tester.tap(find.text(menu.deleteChecked));
        await tester.pumpAndSettle();

        expect(find.text(menu.rename), findsNothing);
        await tester.tap(
          find.widgetWithText(
            FilledButton,
            menu.deleteCheckedDialog.confirm(n: 1),
          ),
        );
        await settleShoppingWrite(tester);

        expect(
          await storedNames(tester, container),
          unorderedEquals(['Joghurt', 'Brot']),
        );
      },
    );

    testWidgets('deleting all items confirms and empties the list', (
      tester,
    ) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: ['Eier'],
      );
      await openMenu(tester);

      await tester.tap(find.text(menu.deleteAll));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, menu.deleteAllDialog.confirm(n: 2)),
      );
      await settleShoppingWrite(tester);

      expect(await storedNames(tester, container), isEmpty);
    });

    testWidgets('sorting the categories shows the sort page', (tester) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      await openMenu(tester);

      await tester.tap(find.text(menu.sortCategories));
      await tester.pumpAndSettle();

      expect(find.byType(ShoppingCategoryOrderPage), findsOneWidget);
      expect(find.text(menu.rename), findsNothing);
    });

    testWidgets('settings shows the settings page', (tester) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      await openMenu(tester);

      await tester.tap(find.text(translations.settings.title));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets('renaming stores the entered name', (tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      await openMenu(tester);

      await tester.tap(find.text(menu.rename));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(TextInputDialog),
          matching: find.byType(TextField),
        ),
        'Party',
      );
      await tester.pump();
      await tester.tap(
        find.widgetWithText(
          FilledButton,
          shoppingList.lists.renameDialog.confirm,
        ),
      );
      await settleShoppingWrite(tester);

      expect(openedListName(container), 'Party');
      expect(find.text(shoppingList.lists.renameDialog.title), findsNothing);
    });

    testWidgets(
      'deleting the only list shows the no-list hint without a vanished notice',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: [],
        );
        await openMenu(tester);

        await tester.tap(find.text(menu.deleteList));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(FilledButton, menu.deleteListDialog.confirm),
        );
        await settleShoppingWrite(tester);

        expect(find.text(shoppingList.lists.noList.title), findsOneWidget);
        expect(container.read(openedShoppingListProvider).notice, isNull);
      },
    );

    testWidgets(
      'deleting the opened list opens its neighbor without a vanished notice',
      (tester) async {
        final container = await openShoppingListTab(tester);
        await createShoppingList(tester, container, 'Alpha');
        final betaId = await createShoppingList(tester, container, 'Beta');
        container.read(openedShoppingListProvider.notifier).open(betaId);
        await tester.pumpAndSettle();
        await openMenu(tester);

        await tester.tap(find.text(menu.deleteList));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(FilledButton, menu.deleteListDialog.confirm),
        );
        await settleShoppingWrite(tester);

        expect(openedListName(container), 'Alpha');
        expect(container.read(openedShoppingListProvider).notice, isNull);
      },
    );

    testWidgets('without a list the stub menu offers only the settings', (
      tester,
    ) async {
      await openShoppingListTab(tester);

      await openMenu(tester);

      expect(find.text(translations.settings.title), findsOneWidget);
      expect(find.text(menu.rename), findsNothing);
      await tester.tap(find.text(translations.settings.title));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
    });
  });
}
