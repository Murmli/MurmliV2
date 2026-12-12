import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/shopping_category_order_page.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/features/shopping_list/views/order/shopping_category_order_row.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final menu = shoppingList.menu;
  final dairyName = shoppingList.categories.dairy;
  final meatName = shoppingList.categories.meatAndFish;

  Finder inHeader(Finder finder) =>
      find.descendant(of: find.byType(HomeHeader), matching: finder);

  Finder inSwitcher(Finder finder) => find.descendant(
    of: find.byType(ShoppingListSwitcherView),
    matching: finder,
  );

  Future<void> tapMenuEntry(WidgetTester tester, String title) async {
    await tester.tap(find.byTooltip(menu.tooltip));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  Future<void> enterEntry(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleShoppingWrite(tester);
  }

  Future<void> confirmDialogWithName(
    WidgetTester tester,
    String name,
    String confirmLabel,
  ) async {
    await tester.enterText(
      find.descendant(
        of: find.byType(TextInputDialog),
        matching: find.byType(TextField),
      ),
      name,
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, confirmLabel));
    await settleShoppingWrite(tester);
  }

  Future<void> openListFromSwitcher(
    WidgetTester tester, {
    required String currentTitle,
    required String target,
  }) async {
    await tester.tap(inHeader(find.text(currentTitle)));
    await tester.pumpAndSettle();
    await tester.tap(inSwitcher(find.text(target)));
    await tester.pumpAndSettle();
  }

  double headerTop(WidgetTester tester, String categoryName) =>
      tester.getTopLeft(find.textContaining('$categoryName · ')).dy;

  Future<String> seedListWithCheckedItem(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await createShoppingList(tester, container, 'Party');
    final listId = await createShoppingList(tester, container, 'Woche');
    final itemIds = await tester.runAsync(
      () => container.read(shoppingItemRepositoryProvider).addItems(listId, [
        const NewShoppingItem(
          name: 'Joghurt',
          category: MarketCategory.miscellaneous,
        ),
        const NewShoppingItem(
          name: 'Eier',
          category: MarketCategory.miscellaneous,
        ),
      ], language: 'de'),
    );
    await tester.runAsync(
      () => container
          .read(shoppingItemRepositoryProvider)
          .setChecked(itemIds!.last, checked: true),
    );
    await tester.pumpAndSettle();
    await openListFromSwitcher(tester, currentTitle: 'Party', target: 'Woche');
    return listId;
  }

  Future<ProviderContainer> restartWithSameData(
    WidgetTester tester,
    ProviderContainer container,
  ) {
    final preferences = container.read(sharedPreferencesProvider);
    return openShoppingListTab(
      tester,
      firstSyncCompleted: false,
      storedPreferences: {
        PreferenceKeys.lastOpenedShoppingListId: preferences.getString(
          PreferenceKeys.lastOpenedShoppingListId,
        )!,
        PreferenceKeys.shoppingListCheckedExpanded:
            preferences.getBool(PreferenceKeys.shoppingListCheckedExpanded) ??
            true,
      },
      database: container.read(appDatabaseProvider),
    );
  }

  group('shopping list run-through', () {
    testWidgets(
      'every flow works in the app: add by free text, check, edit, delete, clean up, create, switch, rename, sort and delete lists',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await openShoppingListTab(tester);

        await tester.tap(find.text(shoppingList.lists.noList.create));
        await tester.pumpAndSettle();
        await confirmDialogWithName(
          tester,
          'Wocheneinkauf',
          shoppingList.lists.createDialog.confirm,
        );
        expect(inHeader(find.text('Wocheneinkauf')), findsOneWidget);

        await enterEntry(tester, '2 Liter Milch');
        await enterEntry(tester, 'Brot');
        await enterEntry(tester, 'Äpfel');
        for (final name in ['Milch', 'Brot', 'Äpfel']) {
          expect(find.text(name), findsOneWidget, reason: name);
        }

        await tester.tap(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Milch')),
        );
        await settleShoppingWrite(tester);
        await waitForCheckedItemsToMove(tester);
        expect(
          find.text(shoppingList.checkedSection(count: 1)),
          findsOneWidget,
        );

        await openShoppingItemEditorFromList(tester, 'Brot');
        await tester.enterText(
          find
              .descendant(
                of: find.byType(BottomSheet),
                matching: find.byType(TextField),
              )
              .first,
          'Vollkornbrot',
        );
        await tester.pump();
        await tester.tap(
          find.widgetWithText(FilledButton, shoppingList.editor.save),
        );
        await settleShoppingWrite(tester);
        expect(find.text('Vollkornbrot'), findsOneWidget);
        expect(find.text('Brot'), findsNothing);

        await tester.tap(find.text('Äpfel'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(shoppingList.item.delete));
        await settleShoppingWrite(tester);
        expect(find.text('Äpfel'), findsNothing);

        await tester.tap(find.text(shoppingList.checkedSectionClear));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(
            FilledButton,
            menu.deleteCheckedDialog.confirm(n: 1),
          ),
        );
        await settleShoppingWrite(tester);
        expect(find.text('Milch'), findsNothing);
        expect(find.text('Vollkornbrot'), findsOneWidget);

        await enterEntry(tester, '2 Liter Milch');
        await enterEntry(tester, '500g Hackfleisch');
        expect(
          headerTop(tester, dairyName),
          lessThan(headerTop(tester, meatName)),
        );

        await tapMenuEntry(tester, menu.sortCategories);
        expect(find.byType(ShoppingCategoryOrderPage), findsOneWidget);
        final dairyRow = find.byWidgetPredicate(
          (widget) =>
              widget is ShoppingCategoryOrderRow &&
              widget.category == MarketCategory.dairy,
        );
        final gesture = await tester.startGesture(
          tester.getCenter(
            find.descendant(
              of: dairyRow,
              matching: find.byIcon(Symbols.drag_indicator_rounded),
            ),
          ),
        );
        await tester.pump();
        final distance = tester.getSize(dairyRow).height * 1.5;
        for (var moved = 0.0; moved < distance; moved += 8) {
          await gesture.moveBy(const Offset(0, 8));
          await tester.pump();
        }
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Zurück'));
        await tester.pumpAndSettle();
        expect(find.byType(ShoppingCategoryOrderPage), findsNothing);
        expect(
          headerTop(tester, meatName),
          lessThan(headerTop(tester, dairyName)),
        );

        await tester.tap(inHeader(find.text('Wocheneinkauf')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(shoppingList.lists.newList));
        await tester.pumpAndSettle();
        await confirmDialogWithName(
          tester,
          'Party',
          shoppingList.lists.createDialog.confirm,
        );
        expect(inHeader(find.text('Party')), findsOneWidget);
        expect(find.text('Vollkornbrot'), findsNothing);

        await openListFromSwitcher(
          tester,
          currentTitle: 'Party',
          target: 'Wocheneinkauf',
        );
        expect(inHeader(find.text('Wocheneinkauf')), findsOneWidget);
        expect(find.text('Vollkornbrot'), findsOneWidget);

        await tapMenuEntry(tester, menu.rename);
        await confirmDialogWithName(
          tester,
          'Woche',
          shoppingList.lists.renameDialog.confirm,
        );
        expect(inHeader(find.text('Woche')), findsOneWidget);
        expect(inHeader(find.text('Wocheneinkauf')), findsNothing);

        await openListFromSwitcher(
          tester,
          currentTitle: 'Woche',
          target: 'Party',
        );
        await tapMenuEntry(tester, menu.deleteList);
        await tester.tap(
          find.widgetWithText(FilledButton, menu.deleteListDialog.confirm),
        );
        await settleShoppingWrite(tester);

        expect(inHeader(find.text('Woche')), findsOneWidget);
        expect(find.text('Vollkornbrot'), findsOneWidget);
        expect(
          headerTop(tester, meatName),
          lessThan(headerTop(tester, dairyName)),
        );
        final lists = await tester.runAsync(
          () =>
              container.read(shoppingListRepositoryProvider).watchLists().first,
        );
        expect([for (final list in lists!) list.name], ['Woche']);
        semantics.dispose();
      },
    );

    testWidgets('after a restart the opened list and the collapsed checked '
        'section are the same', (tester) async {
      final container = await openShoppingListTab(tester);
      await seedListWithCheckedItem(tester, container);
      expect(find.text('Eier'), findsOneWidget);
      await tester.tap(find.text(shoppingList.checkedSection(count: 1)));
      await tester.pumpAndSettle();
      expect(find.text('Eier'), findsNothing);

      await restartWithSameData(tester, container);

      expect(inHeader(find.text('Woche')), findsOneWidget);
      expect(find.text('Joghurt'), findsOneWidget);
      expect(find.text(shoppingList.checkedSection(count: 1)), findsOneWidget);
      expect(find.text('Eier'), findsNothing);
    });

    testWidgets('after a restart the opened list and the expanded checked '
        'section are the same', (tester) async {
      final container = await openShoppingListTab(tester);
      await seedListWithCheckedItem(tester, container);
      for (var toggle = 0; toggle < 2; toggle++) {
        await tester.tap(find.text(shoppingList.checkedSection(count: 1)));
        await tester.pumpAndSettle();
      }
      expect(find.text('Eier'), findsOneWidget);

      await restartWithSameData(tester, container);

      expect(inHeader(find.text('Woche')), findsOneWidget);
      expect(find.text('Joghurt'), findsOneWidget);
      expect(find.text('Eier'), findsOneWidget);
    });
  });
}
