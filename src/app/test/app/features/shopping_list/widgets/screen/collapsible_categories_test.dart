import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/collapsed_shopping_categories_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/reduced_motion.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final shoppingList = AppLocale.de.buildSync().shoppingList;
  String dairyHeader(int count) =>
      shoppingList.categorySection(name: 'Milchprodukte', count: count);
  String miscellaneousHeader(int count) =>
      shoppingList.categorySection(name: 'Verschiedenes', count: count);

  Future<void> submitEntry(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settleShoppingWrite(tester);
  }

  Future<void> addItem(
    WidgetTester tester,
    ProviderContainer container,
    String listId,
    String name, {
    MarketCategory category = MarketCategory.miscellaneous,
  }) async {
    await tester.runAsync(
      () => container.read(shoppingItemRepositoryProvider).addItems(listId, [
        NewShoppingItem(name: name, category: category),
      ], language: 'de'),
    );
    await tester.pumpAndSettle();
  }

  Future<void> chooseCategory(WidgetTester tester, String label) async {
    await tester.scrollUntilVisible(
      find.text(label),
      100,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text(label));
    await settleShoppingWrite(tester);
  }

  group('collapsible categories', () {
    testWidgets('a tap on the header collapses the category to its header and '
        'a second tap shows its rows again', (tester) async {
      disableAnimations(tester);
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Brot', 'Salz'],
        checkedNames: [],
      );

      await tester.tap(find.text(miscellaneousHeader(2)));
      await tester.pumpAndSettle();

      expect(find.text(miscellaneousHeader(2)), findsOneWidget);
      expect(find.text('Brot'), findsNothing);

      await tester.tap(find.text(miscellaneousHeader(2)));
      await tester.pumpAndSettle();

      expect(find.text('Brot'), findsOneWidget);
    });

    testWidgets('a collapsed category stays collapsed in another list and '
        'after a restart', (tester) async {
      disableAnimations(tester);
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Brot'],
        checkedNames: [],
      );
      await tester.tap(find.text(miscellaneousHeader(1)));
      await tester.pumpAndSettle();

      final secondListId = await createShoppingList(
        tester,
        container,
        'Drogerie',
      );
      await addItem(tester, container, secondListId, 'Seife');
      container.read(openedShoppingListProvider.notifier).open(secondListId);
      await tester.pumpAndSettle();

      expect(find.text(miscellaneousHeader(1)), findsOneWidget);
      expect(find.text('Seife'), findsNothing);

      final preferences = container.read(sharedPreferencesProvider);
      final restarted = await openShoppingListTab(
        tester,
        firstSyncCompleted: false,
        storedPreferences: {
          PreferenceKeys.lastOpenedShoppingListId: secondListId,
          PreferenceKeys.shoppingListCollapsedCategories: preferences
              .getStringList(PreferenceKeys.shoppingListCollapsedCategories)!,
        },
        database: container.read(appDatabaseProvider),
      );

      expect(restarted.read(collapsedShoppingCategoriesProvider), {
        MarketCategory.miscellaneous,
      });
      expect(find.text(miscellaneousHeader(1)), findsOneWidget);
      expect(find.text('Seife'), findsNothing);
    });

    testWidgets('a new item from the entry field expands its collapsed '
        'category', (tester) async {
      disableAnimations(tester);
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: [],
        checkedNames: [],
      );
      await submitEntry(tester, 'Milch');
      await tester.tap(find.text(miscellaneousHeader(1)));
      await tester.pumpAndSettle();
      expect(find.text('Milch'), findsNothing);

      await submitEntry(tester, 'Brot');

      expect(find.text('Milch'), findsOneWidget);
      expect(find.text('Brot'), findsOneWidget);
      expect(container.read(collapsedShoppingCategoriesProvider), isEmpty);
    });

    testWidgets('changing the category in the editor expands the collapsed '
        'target category', (tester) async {
      disableAnimations(tester);
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      await addItem(
        tester,
        container,
        container.read(openedShoppingListProvider).listId!,
        'Milch',
        category: MarketCategory.dairy,
      );
      await tester.tap(find.text(dairyHeader(1)));
      await tester.pumpAndSettle();

      await openShoppingItemEditorFromList(tester, 'Joghurt');
      await openCategorySheetFromEditor(tester);
      await chooseCategory(tester, 'Milchprodukte');
      await tester.tap(
        find.widgetWithText(FilledButton, shoppingList.editor.save),
      );
      await settleShoppingWrite(tester);

      expect(find.text(dairyHeader(2)), findsOneWidget);
      expect(find.text('Joghurt'), findsOneWidget);
      expect(find.text('Milch'), findsOneWidget);
      expect(container.read(collapsedShoppingCategoriesProvider), isEmpty);
    });

    testWidgets('changing the category from the item menu moves the item and '
        'shows a category again that was collapsed before it disappeared', (
      tester,
    ) async {
      disableAnimations(tester);
      final container = await openShoppingListTab(
        tester,
        storedPreferences: {
          PreferenceKeys.shoppingListCollapsedCategories: ['dairy'],
        },
      );
      final listId = await createShoppingList(
        tester,
        container,
        'Wocheneinkauf',
      );
      await addItem(tester, container, listId, 'Joghurt');

      await tester.tap(find.text('Joghurt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(shoppingList.item.changeCategory));
      await tester.pumpAndSettle();
      expect(find.text(shoppingList.editor.categorySheetTitle), findsOneWidget);
      await chooseCategory(tester, 'Milchprodukte');

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text(dairyHeader(1)), findsOneWidget);
      expect(find.text(miscellaneousHeader(1)), findsNothing);
      expect(find.text('Joghurt'), findsOneWidget);
      expect(container.read(collapsedShoppingCategoriesProvider), isEmpty);
    });
  });
}
