import 'dart:async';

import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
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

import '../../../../../helpers/lifecycle.dart';
import '../../../../../helpers/page_stack.dart';
import '../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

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
    String listId, {
    String? otherListId,
    String? listIdOfRejectedChange,
  }) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(
      () => database.transaction(() async {
        for (final removedListId in [listId, ?otherListId]) {
          final list = await (database.select(
            database.shoppingLists,
          )..where((table) => table.id.equals(removedListId))).getSingle();
          await (database.delete(
            database.shoppingLists,
          )..where((table) => table.id.equals(removedListId))).go();
          await insertSyncNotice(
            database,
            SyncNoticeKind.removedScope,
            scopeId: removedListId,
            label: list.name,
          );
        }
        if (listIdOfRejectedChange != null) {
          await insertSyncNotice(
            database,
            SyncNoticeKind.rejectedCommand,
            scopeId: listIdOfRejectedChange,
            reason: 'invalid',
          );
        }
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

  Future<void> closeSwitcher(WidgetTester tester) async {
    await tester.tapAt(const Offset(5, 5));
    await settleShoppingWrite(tester);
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

    group('without a notice, the sort page', () {
      late FakeInvitationServer server;

      Future<void> syncNow(
        WidgetTester tester,
        ProviderContainer container,
      ) async {
        await tester.runAsync(container.read(syncCoreProvider).runRound);
        await settleJoining(tester);
      }

      Future<ProviderContainer> openSortPageOfAlpha(WidgetTester tester) async {
        server = FakeInvitationServer()
          ..scopes = [listBlock('alpha', 'Alpha'), listBlock('beta', 'Beta')];
        final container = await openShoppingListTab(
          tester,
          overrides: [inBackground],
        );
        server.connect(container);
        await syncNow(tester, container);
        expect(inHeader(find.text('Alpha')), findsOneWidget);
        unawaited(
          container
              .read(appRouterProvider)
              .push(const ShoppingCategoryOrderRoute()),
        );
        await settleJoining(tester);
        expect(find.byType(ShoppingCategoryOrderPage), findsOneWidget);
        return container;
      }

      testWidgets('closes when the own account has left or deleted the list on '
          'another device', (tester) async {
        final container = await openSortPageOfAlpha(tester);
        server.takeList('alpha', removedByOwnAccount: true);

        await syncNow(tester, container);

        expect(find.byType(ShoppingCategoryOrderPage), findsNothing);
        expect(inHeader(find.text('Beta')), findsOneWidget);
        expect(container.read(openedShoppingListProvider).notice, isNull);
        expect(find.byType(ShoppingListSwitcherView), findsNothing);
      });

      testWidgets('gives way to the sign-in when the session ends', (
        tester,
      ) async {
        final container = await openSortPageOfAlpha(tester);

        container.read(signedInAccountProvider.notifier).state = null;
        await settleJoining(tester);

        expect(tester.takeException(), isNull);
        expect(pageStackOf(container), [OnboardingRoute.name]);
      });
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

    testWidgets('a switcher that was already open shows the notice and stays '
        'closed afterwards', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      final database = container.read(appDatabaseProvider);
      await tester.tap(inHeader(find.text('Alpha')));
      await tester.pumpAndSettle();
      expect(find.byType(ShoppingListSwitcherView), findsOneWidget);

      await removeFromOutside(tester, container, alphaId);
      await settleShoppingWrite(tester);

      expectSwitcherWithNotice();
      expect(await readSyncNoticeIds(tester, database), isEmpty);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(ShoppingListSwitcherView), findsNothing);
      expect(container.read(openedShoppingListProvider).notice, isNull);
    });

    testWidgets('a notice arriving under a rename dialog of the switcher is '
        'settled once the dialog closes', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      final database = container.read(appDatabaseProvider);
      await tester.tap(inHeader(find.text('Alpha')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byTooltip(shoppingList.lists.renameList(name: 'Beta')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextInputDialog), findsOneWidget);

      await removeFromOutside(tester, container, alphaId);
      await settleShoppingWrite(tester);

      expect(find.byType(TextInputDialog), findsOneWidget);
      expect(await readSyncNoticeIds(tester, database), hasLength(1));

      await tester.tapAt(const Offset(5, 5));
      await settleShoppingWrite(tester);

      expect(find.byType(TextInputDialog), findsNothing);
      expectSwitcherWithNotice();
      expect(await readSyncNoticeIds(tester, database), isEmpty);

      await closeSwitcher(tester);

      expect(find.byType(ShoppingListSwitcherView), findsNothing);
    });

    testWidgets('another list removed together with the opened one is named '
        'after the switcher closes', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      final database = container.read(appDatabaseProvider);
      final gammaId = await createShoppingList(tester, container, 'Gamma');

      await removeFromOutside(tester, container, alphaId, otherListId: gammaId);
      await settleShoppingWrite(tester);

      expectSwitcherWithNotice();
      expect(find.byType(SnackBar), findsNothing);
      expect(await readSyncNoticeIds(tester, database), hasLength(1));

      await closeSwitcher(tester);

      expect(find.byType(ShoppingListSwitcherView), findsNothing);
      expect(find.text(unavailable(name: 'Gamma')), findsOneWidget);
      expect(await readSyncNoticeIds(tester, database), isEmpty);
    });

    testWidgets('a change rejected together with the removal of the opened '
        'list is reported after the switcher closes', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      final database = container.read(appDatabaseProvider);

      await removeFromOutside(
        tester,
        container,
        alphaId,
        listIdOfRejectedChange: 'other-list',
      );
      await settleShoppingWrite(tester);

      expectSwitcherWithNotice();
      expect(find.byType(SnackBar), findsNothing);
      expect(await readSyncNoticeIds(tester, database), hasLength(1));

      await closeSwitcher(tester);

      expect(find.byType(ShoppingListSwitcherView), findsNothing);
      expect(find.text(shoppingList.unappliedChanges.general), findsOneWidget);
      expect(await readSyncNoticeIds(tester, database), isEmpty);
    });

    testWidgets('a list removed in the background opens the switcher after '
        'returning to the foreground', (tester) async {
      final (container, alphaId) = await openTabWithAlphaAndBeta(tester);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        await changeLifecycleState(tester, state);
      }

      await removeFromOutside(tester, container, alphaId);

      expect(find.byType(ShoppingListSwitcherView), findsNothing);

      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        await changeLifecycleState(tester, state);
      }
      await settleShoppingWrite(tester);

      expectSwitcherWithNotice();
      expect(find.byType(SnackBar), findsNothing);
      expect(
        await readSyncNoticeIds(tester, container.read(appDatabaseProvider)),
        isEmpty,
      );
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
