import 'dart:async';
import 'dart:convert';

import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/features/home/home_page.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/providers/categories/shopping_category_order_provider.dart';
import 'package:app/app/features/shopping_list/providers/categories/shopping_category_order_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/shopping_category_order_page.dart';
import 'package:app/app/features/shopping_list/views/order/shopping_category_order_row.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/account_statuses.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final categoryOrder = AppLocale.de.buildSync().shoppingList.categoryOrder;
  final sortTitle = AppLocale.de.buildSync().shoppingList.menu.sortCategories;
  final reversed = MarketCategory.values.reversed.toList();

  Future<ProviderContainer> openSortPage(
    WidgetTester tester, {
    List<MarketCategory>? storedOrder,
    List<Override> overrides = const [],
    bool settle = true,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = await openShoppingListTab(tester, overrides: overrides);
    if (storedOrder != null) {
      await tester.runAsync(
        () => container
            .read(shoppingCategoryOrderRepositoryProvider)
            .setCategoryOrder(storedOrder),
      );
    }
    unawaited(
      container
          .read(appRouterProvider)
          .push(const ShoppingCategoryOrderRoute()),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    return container;
  }

  List<MarketCategory> shownOrder(WidgetTester tester) => tester
      .widgetList<ShoppingCategoryOrderRow>(
        find.byType(ShoppingCategoryOrderRow),
      )
      .map((row) => row.category)
      .toList();

  Future<List<String>> lastQueuedOrder(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final database = container.read(appDatabaseProvider);
    final commands = await tester.runAsync(
      () => database.select(database.syncCommands).get(),
    );
    final fields = jsonDecode(commands!.last.fields!) as Map<String, Object?>;
    return (fields['categories']! as List<Object?>).cast<String>();
  }

  Future<void> deleteOpenedListFromOutside(
    WidgetTester tester,
    ProviderContainer container,
    String listId,
  ) async {
    await tester.runAsync(
      () => container.read(shoppingListRepositoryProvider).deleteList(listId),
    );
    await tester.pumpAndSettle();
  }

  group('ShoppingCategoryOrderScreen', () {
    testWidgets('shows the stored category order', (tester) async {
      await openSortPage(tester, storedOrder: reversed);

      expect(shownOrder(tester), reversed);
    });

    testWidgets('moving a category queues the new order at once', (
      tester,
    ) async {
      final container = await openSortPage(tester, storedOrder: reversed);

      await tester.tap(find.byTooltip('„Verschiedenes“ nach unten'));
      await tester.pumpAndSettle();

      final expected = [reversed[1], reversed[0], ...reversed.skip(2)];
      expect(await lastQueuedOrder(tester, container), [
        for (final category in expected) category.key,
      ]);
      expect(shownOrder(tester), expected);
    });

    testWidgets('restoring the default after confirmation queues the empty '
        'order', (tester) async {
      final container = await openSortPage(tester, storedOrder: reversed);

      await tester.tap(find.text(categoryOrder.restoreDefault));
      await tester.pumpAndSettle();
      await tester.tap(find.text(categoryOrder.resetDialog.confirm));
      await tester.pumpAndSettle();

      expect(await lastQueuedOrder(tester, container), isEmpty);
      expect(shownOrder(tester), MarketCategory.values);
    });

    for (final (name, attempt) in [
      ('moving a category', find.byTooltip('„Verschiedenes“ nach unten')),
      ('restoring the default', find.text(categoryOrder.restoreDefault)),
    ]) {
      testWidgets('$name without the right to write opens only the hint and '
          'keeps the order', (tester) async {
        final container = await openSortPage(tester, storedOrder: reversed);
        await storeAccountStatus(tester, container, readOnlyStatus);

        await tester.tap(attempt);
        await tester.pumpAndSettle();

        expect(
          find.text(AppLocale.de.buildSync().accountRestriction.titles.write),
          findsOneWidget,
        );
        expect(find.text(categoryOrder.resetDialog.title), findsNothing);
        expect(shownOrder(tester), reversed);
        expect(await lastQueuedOrder(tester, container), [
          for (final category in reversed) category.key,
        ]);
      });
    }

    testWidgets('the back button returns to the list', (tester) async {
      await openSortPage(tester);

      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();

      expect(find.byType(ShoppingCategoryOrderPage), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('shows the header with a progress indicator while the order '
        'is loading', (tester) async {
      final neverEmitting = StreamController<List<MarketCategory>>();
      addTearDown(neverEmitting.close);

      await openSortPage(
        tester,
        settle: false,
        overrides: [
          shoppingCategoryOrderProvider.overrideWith(
            (ref) => neverEmitting.stream,
          ),
        ],
      );

      expect(find.text(sortTitle), findsOneWidget);
      expect(find.byTooltip('Zurück'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(ShoppingCategoryOrderRow), findsNothing);
    });

    testWidgets('shows the header when the order cannot be read', (
      tester,
    ) async {
      await openSortPage(
        tester,
        overrides: [
          shoppingCategoryOrderProvider.overrideWith(
            (ref) => Stream.error(StateError('unreadable')),
          ),
        ],
      );

      expect(find.text(sortTitle), findsOneWidget);
      expect(find.byTooltip('Zurück'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(ShoppingCategoryOrderRow), findsNothing);
    });

    testWidgets('the back button leaves the page while the order is loading', (
      tester,
    ) async {
      final neverEmitting = StreamController<List<MarketCategory>>();
      addTearDown(neverEmitting.close);
      await openSortPage(
        tester,
        settle: false,
        overrides: [
          shoppingCategoryOrderProvider.overrideWith(
            (ref) => neverEmitting.stream,
          ),
        ],
      );

      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();

      expect(find.byType(ShoppingCategoryOrderPage), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('closes when the opened list vanishes from outside', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      final listId = await createShoppingList(tester, container, 'Einkauf');
      unawaited(
        container
            .read(appRouterProvider)
            .push(const ShoppingCategoryOrderRoute()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ShoppingCategoryOrderPage), findsOneWidget);

      await deleteOpenedListFromOutside(tester, container, listId);

      expect(find.byType(ShoppingCategoryOrderPage), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('closes together with its reset confirmation when the opened '
        'list vanishes', (tester) async {
      final container = await openShoppingListTab(tester);
      final listId = await createShoppingList(tester, container, 'Einkauf');
      await tester.runAsync(
        () => container
            .read(shoppingCategoryOrderRepositoryProvider)
            .setCategoryOrder(reversed),
      );
      unawaited(
        container
            .read(appRouterProvider)
            .push(const ShoppingCategoryOrderRoute()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(categoryOrder.restoreDefault));
      await tester.pumpAndSettle();
      expect(find.text(categoryOrder.resetDialog.title), findsOneWidget);

      await deleteOpenedListFromOutside(tester, container, listId);

      expect(find.text(categoryOrder.resetDialog.title), findsNothing);
      expect(find.byType(ShoppingCategoryOrderPage), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
    });
  });
}
