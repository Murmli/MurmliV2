import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/features/shopping_list/data/parser/mock_shopping_item_parser.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_parser_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_app.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  const account = Account(id: 'account');
  const maximumItemsPerList = 1000;

  final instantParser = shoppingItemParserProvider.overrideWithValue(
    const MockShoppingItemParser(delay: Duration.zero),
  );

  Future<ProviderContainer> openTab(
    WidgetTester tester, {
    bool firstSyncCompleted = true,
    bool networkAvailable = true,
  }) async {
    final container = await pumpApp(
      tester,
      signedInAccount: account,
      firstSyncCompleted: firstSyncCompleted,
      overrides: [instantParser],
    );
    container.read(networkAvailableProvider.notifier).state = networkAvailable;
    await tester.tap(find.text(translations.home.tabs.shoppingList.label));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> settleWrite(WidgetTester tester) async {
    for (var round = 0; round < 5; round++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }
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

  Future<String> createList(
    WidgetTester tester,
    ProviderContainer container,
    String name,
  ) async {
    final listId = await tester.runAsync(
      () => container.read(shoppingListRepositoryProvider).createList(name),
    );
    await tester.pumpAndSettle();
    return listId!;
  }

  Future<ProviderContainer> openTabWithItems(
    WidgetTester tester, {
    required List<String> openNames,
    required List<String> checkedNames,
  }) async {
    final container = await openTab(tester);
    final listId = await createList(tester, container, 'Wocheneinkauf');
    final itemIds = await tester.runAsync(
      () => container.read(shoppingItemRepositoryProvider).addItems(listId, [
        for (final name in [...openNames, ...checkedNames])
          NewShoppingItem(name: name, category: MarketCategory.miscellaneous),
      ], language: 'de'),
    );
    for (final itemId in itemIds!.skip(openNames.length)) {
      await tester.runAsync(
        () => container
            .read(shoppingItemRepositoryProvider)
            .setChecked(itemId, checked: true),
      );
    }
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> fillList(
    WidgetTester tester,
    ProviderContainer container,
    String listId,
    int count,
  ) async {
    await tester.runAsync(
      () => container.read(shoppingItemRepositoryProvider).addItems(listId, [
        for (var index = 0; index < count; index++)
          NewShoppingItem(
            name: 'Artikel $index',
            category: MarketCategory.miscellaneous,
          ),
      ], language: 'de'),
    );
    await tester.pumpAndSettle();
  }

  group('ShoppingListScreen', () {
    testWidgets(
      'before the first sync only the loading state shows without the entry field',
      (tester) async {
        await openTab(tester, firstSyncCompleted: false);

        expect(find.text(shoppingList.loading.title), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.text(shoppingList.loading.offline), findsNothing);
      },
    );

    testWidgets(
      'before the first sync without a network the loading state explains that the list appears once online',
      (tester) async {
        await openTab(
          tester,
          firstSyncCompleted: false,
          networkAvailable: false,
        );

        expect(find.text(shoppingList.loading.title), findsOneWidget);
        expect(find.text(shoppingList.loading.offline), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
      },
    );

    testWidgets(
      'after the first sync without a list the hint shows and creating a list opens it with the entry field',
      (tester) async {
        final container = await openTab(tester);

        expect(find.text(shoppingList.lists.noList.title), findsOneWidget);
        expect(find.byType(TextField), findsNothing);

        await tester.tap(find.text(shoppingList.lists.noList.create));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Wocheneinkauf');
        await tester.pump();
        await tester.tap(
          find.widgetWithText(
            FilledButton,
            shoppingList.lists.createDialog.confirm,
          ),
        );
        await settleWrite(tester);

        expect(find.text(shoppingList.lists.noList.title), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
        expect(container.read(openedShoppingListProvider).listId, isNotNull);
      },
    );

    testWidgets(
      'submitting text on a list with 1,000 items shows the full list message and adds nothing',
      (tester) async {
        final container = await openTab(tester);
        final listId = await createList(tester, container, 'Wocheneinkauf');
        await fillList(tester, container, listId, maximumItemsPerList);

        await tester.enterText(find.byType(TextField).first, 'Milch');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settleWrite(tester);

        expect(find.text(shoppingList.limits.itemsPerList), findsOneWidget);
        final items = await tester.runAsync(
          () => container.read(shoppingItemsProvider(listId).future),
        );
        expect(items, hasLength(maximumItemsPerList));
      },
    );

    testWidgets('editing an item through the item menu saves the new name', (
      tester,
    ) async {
      await openTabWithItems(tester, openNames: ['Joghurt'], checkedNames: []);

      await tester.tap(find.text('Joghurt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(shoppingList.item.edit));
      await tester.pumpAndSettle();
      await tester.enterText(
        find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(TextField),
            )
            .first,
        'Joghurt natur',
      );
      await tester.pump();
      await tester.tap(
        find.widgetWithText(FilledButton, shoppingList.editor.save),
      );
      await settleWrite(tester);

      expect(find.text('Joghurt natur'), findsOneWidget);
      expect(find.text('Joghurt'), findsNothing);
      expect(find.text(shoppingList.editor.title), findsNothing);
    });

    testWidgets(
      'deleting an item through the item menu removes the row without a message',
      (tester) async {
        await openTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );

        await tester.tap(find.text('Joghurt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(shoppingList.item.delete));
        await settleWrite(tester);

        expect(find.text('Joghurt'), findsNothing);
        expect(find.text('Brot'), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
      },
    );

    testWidgets('swiping a row removes the item', (tester) async {
      final container = await openTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );

      await tester.drag(find.text('Joghurt'), const Offset(-400, 0));
      await settleWrite(tester);

      expect(await storedNames(tester, container), ['Brot']);
      expect(find.text('Joghurt'), findsNothing);
    });

    testWidgets(
      'tapping the tile of an item moves it into the checked section',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await openTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: [],
        );

        await tester.tap(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Joghurt')),
        );
        await settleWrite(tester);

        expect(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Joghurt')),
          findsOneWidget,
        );
        expect(
          find.text(shoppingList.checkedSection(count: 1)),
          findsOneWidget,
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'confirming the cleanup of the checked section removes only the checked items',
      (tester) async {
        final container = await openTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: ['Eier', 'Saft'],
        );

        await tester.tap(find.text(shoppingList.checkedSectionClear));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(
            FilledButton,
            shoppingList.menu.deleteCheckedDialog.confirm(n: 2),
          ),
        );
        await settleWrite(tester);

        expect(
          await storedNames(tester, container),
          unorderedEquals(['Joghurt', 'Brot']),
        );
        expect(find.byType(ShoppingItemRow), findsNWidgets(2));
      },
    );

    testWidgets(
      'cancelling the cleanup of the checked section keeps every item',
      (tester) async {
        final container = await openTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: ['Eier'],
        );

        await tester.tap(find.text(shoppingList.checkedSectionClear));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(shoppingList.menu.deleteCheckedDialog.cancel),
        );
        await settleWrite(tester);

        expect(await storedNames(tester, container), hasLength(2));
      },
    );
  });
}
