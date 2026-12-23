import 'dart:async';

import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/core/sync/sync_notice.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/shopping_category_order_page.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final unavailable = shoppingList.lists.unavailable;

  Finder inHeader(Finder finder) =>
      find.descendant(of: find.byType(HomeHeader), matching: finder);

  Future<(ProviderContainer, String)> openTabWithAlphaAndBeta(
    WidgetTester tester,
  ) async {
    final container = await openShoppingListTab(tester);
    final alphaId = await createShoppingList(tester, container, 'Alpha');
    await createShoppingList(tester, container, 'Beta');
    expect(inHeader(find.text('Alpha')), findsOneWidget);
    return (container, alphaId);
  }

  Future<void> removeFromOutside(
    WidgetTester tester,
    ProviderContainer container,
    String listId,
  ) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(
      () => database.transaction(() async {
        final list = await (database.select(
          database.shoppingLists,
        )..where((table) => table.id.equals(listId))).getSingle();
        await (database.delete(
          database.shoppingLists,
        )..where((table) => table.id.equals(listId))).go();
        await insertSyncNotice(
          database,
          SyncNoticeKind.removedScope,
          scopeId: listId,
          label: list.name,
        );
      }),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<List<String>> storedNames(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final lists = await tester.runAsync(
      () => container.read(shoppingListRepositoryProvider).watchLists().first,
    );
    return [for (final list in lists!) list.name];
  }

  void expectSwitcherWithNotice() {
    expect(find.byType(ShoppingListSwitcherView), findsOneWidget);
    expect(find.text(unavailable(name: 'Alpha')), findsOneWidget);
  }

  group('vanished list notice', () {
    testWidgets(
      'a list removed on the visible tab opens the switcher at once',
      (tester) async {
        final (container, alphaId) = await openTabWithAlphaAndBeta(tester);

        await removeFromOutside(tester, container, alphaId);

        expect(inHeader(find.text('Beta')), findsOneWidget);
        expectSwitcherWithNotice();
      },
    );

    testWidgets('the switcher alone shows the notice of the opened list and '
        'settles it', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      final database = container.read(appDatabaseProvider);

      await removeFromOutside(tester, container, alphaId);
      await settleShoppingWrite(tester);

      expectSwitcherWithNotice();
      expect(find.byType(SnackBar), findsNothing);
      expect(await readSyncNoticeIds(tester, database), isEmpty);

      await tester.tapAt(const Offset(5, 5));
      await settleShoppingWrite(tester);

      expect(find.text(unavailable(name: 'Alpha')), findsNothing);
    });

    testWidgets('a list removed while another tab is active opens the '
        'switcher after returning to the list tab', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      await openTab(tester, translations.home.tabs.planner.label);

      await removeFromOutside(tester, container, alphaId);

      expect(find.byType(ShoppingListSwitcherView), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(container.read(openedShoppingListProvider).notice, isNotNull);

      await openTab(tester, translations.home.tabs.shoppingList.label);

      expectSwitcherWithNotice();
    });

    testWidgets('a list removed under Settings opens the switcher after going '
        'back', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      final router = container.read(appRouterProvider);
      unawaited(router.push(const SettingsRoute()));
      await tester.pumpAndSettle();

      await removeFromOutside(tester, container, alphaId);

      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.byType(ShoppingListSwitcherView), findsNothing);

      unawaited(router.maybePop());
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPage), findsNothing);
      expectSwitcherWithNotice();
    });

    testWidgets('a list removed under the sort page closes it and opens the '
        'switcher over the list', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      unawaited(
        container
            .read(appRouterProvider)
            .push(const ShoppingCategoryOrderRoute()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ShoppingCategoryOrderPage), findsOneWidget);

      await removeFromOutside(tester, container, alphaId);

      expect(find.byType(ShoppingCategoryOrderPage), findsNothing);
      expectSwitcherWithNotice();
    });

    testWidgets('an open item editor of the vanished list closes before the '
        'switcher opens', (tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      await createShoppingList(tester, container, 'Beta');
      final listId = container.read(openedShoppingListProvider).listId!;
      await openShoppingItemEditorFromList(tester, 'Joghurt');
      expect(find.text(shoppingList.editor.title), findsOneWidget);

      await removeFromOutside(tester, container, listId);

      expect(find.text(shoppingList.editor.title), findsNothing);
      expect(find.byType(ShoppingListSwitcherView), findsOneWidget);
      expect(find.text(unavailable(name: 'Wocheneinkauf')), findsOneWidget);
    });

    testWidgets('an open rename dialog of the vanished list closes without '
        'renaming anything', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(shoppingList.menu.rename));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(TextInputDialog),
          matching: find.byType(TextField),
        ),
        'Party',
      );
      await tester.pump();
      expect(find.byType(TextInputDialog), findsOneWidget);

      await removeFromOutside(tester, container, alphaId);

      expect(find.byType(TextInputDialog), findsNothing);
      expect(await storedNames(tester, container), ['Beta']);
      expectSwitcherWithNotice();
    });

    testWidgets('closing the switcher acknowledges the notice and it does not '
        'reopen', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      await removeFromOutside(tester, container, alphaId);
      expectSwitcherWithNotice();

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(container.read(openedShoppingListProvider).notice, isNull);
      expect(find.byType(ShoppingListSwitcherView), findsNothing);
    });

    testWidgets('a list synced in while the switcher shows the notice does not '
        'reopen it after closing', (tester) async {
      final container = await openShoppingListTab(tester);
      final alphaId = await createShoppingList(tester, container, 'Alpha');
      await removeFromOutside(tester, container, alphaId);
      expectSwitcherWithNotice();

      await createShoppingList(tester, container, 'Beta');
      expect(find.byType(ShoppingListSwitcherView), findsOneWidget);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(container.read(openedShoppingListProvider).notice, isNull);
      expect(find.byType(ShoppingListSwitcherView), findsNothing);
      expect(inHeader(find.text('Beta')), findsOneWidget);
    });

    testWidgets('deleting the opened list through the options menu shows no '
        'notice', (tester) async {
      final (container, _) = await openTabWithAlphaAndBeta(tester);
      await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(shoppingList.menu.deleteList));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          FilledButton,
          shoppingList.menu.deleteListDialog.confirm,
        ),
      );
      await settleShoppingWrite(tester);

      expect(inHeader(find.text('Beta')), findsOneWidget);
      expect(find.byType(ShoppingListSwitcherView), findsNothing);
      expect(container.read(openedShoppingListProvider).notice, isNull);
    });
  });
}
