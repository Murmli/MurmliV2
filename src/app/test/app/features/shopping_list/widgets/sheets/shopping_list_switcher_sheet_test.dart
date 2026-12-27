import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/core/time/clock_provider.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/reduced_motion.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;

  Finder inHeader(Finder finder) =>
      find.descendant(of: find.byType(HomeHeader), matching: finder);

  Finder inSwitcher(Finder finder) => find.descendant(
    of: find.byType(ShoppingListSwitcherView),
    matching: finder,
  );

  Future<void> openSwitcher(WidgetTester tester, String currentTitle) async {
    await tester.tap(inHeader(find.text(currentTitle)));
    await tester.pumpAndSettle();
  }

  Future<void> enterNameAndConfirm(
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

  Future<List<String>> listNames(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final lists = await tester.runAsync(
      () => container.read(shoppingListRepositoryProvider).watchLists().first,
    );
    return [for (final list in lists!) list.name];
  }

  group('ShoppingListSwitcherSheet', () {
    testWidgets(
      'the title tap opens the switcher with the opened list marked',
      (tester) async {
        final handle = tester.ensureSemantics();
        final container = await openShoppingListTab(tester);
        await createShoppingList(tester, container, 'Alpha');
        await createShoppingList(tester, container, 'Beta');

        await openSwitcher(tester, 'Alpha');

        expect(inSwitcher(find.text('Alpha')), findsOneWidget);
        expect(inSwitcher(find.text('Beta')), findsOneWidget);
        expect(
          find.semantics.byValue(shoppingList.lists.opened),
          findsOneWidget,
        );
        handle.dispose();
      },
    );

    testWidgets('a tap on a list opens it and closes the switcher', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      await createShoppingList(tester, container, 'Alpha');
      await createShoppingList(tester, container, 'Beta');
      await openSwitcher(tester, 'Alpha');

      await tester.tap(inSwitcher(find.text('Beta')));
      await tester.pumpAndSettle();

      expect(find.byType(ShoppingListSwitcherView), findsNothing);
      expect(inHeader(find.text('Beta')), findsOneWidget);
    });

    testWidgets(
      'the switcher lists the lists opened last first and the never opened ones by name',
      (tester) async {
        var now = DateTime.utc(2026, 12, 13, 9);
        final container = await openShoppingListTab(
          tester,
          overrides: [appClockProvider.overrideWithValue(Clock(() => now))],
        );
        await createShoppingList(tester, container, 'Alpha');
        await createShoppingList(tester, container, 'Delta');
        await createShoppingList(tester, container, 'Beta');
        await createShoppingList(tester, container, 'Charlie');
        now = now.add(const Duration(minutes: 1));
        await openSwitcher(tester, 'Alpha');
        await tester.tap(inSwitcher(find.text('Charlie')));
        await tester.pumpAndSettle();

        await openSwitcher(tester, 'Charlie');

        final rowTops = {
          for (final name in ['Alpha', 'Beta', 'Charlie', 'Delta'])
            name: tester.getTopLeft(inSwitcher(find.text(name))).dy,
        };
        expect(
          rowTops.keys.toList()..sort(
            (first, second) => rowTops[first]!.compareTo(rowTops[second]!),
          ),
          ['Charlie', 'Alpha', 'Beta', 'Delta'],
        );
      },
    );

    testWidgets('opening a list keeps the order of the closing switcher', (
      tester,
    ) async {
      var now = DateTime.utc(2026, 12, 13, 9);
      final container = await openShoppingListTab(
        tester,
        overrides: [appClockProvider.overrideWithValue(Clock(() => now))],
      );
      await createShoppingList(tester, container, 'Zeta');
      await createShoppingList(tester, container, 'Alpha');
      await openSwitcher(tester, 'Zeta');
      now = now.add(const Duration(minutes: 1));

      await tester.tap(inSwitcher(find.text('Alpha')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        tester.getTopLeft(inSwitcher(find.text('Alpha'))).dy,
        greaterThan(tester.getTopLeft(inSwitcher(find.text('Zeta'))).dy),
      );
    });

    testWidgets(
      'the new list entry closes the switcher and opens the created list',
      (tester) async {
        final container = await openShoppingListTab(tester);
        await createShoppingList(tester, container, 'Alpha');
        await openSwitcher(tester, 'Alpha');

        await tester.tap(find.text(shoppingList.lists.newList));
        await tester.pumpAndSettle();

        expect(find.byType(ShoppingListSwitcherView), findsNothing);
        expect(find.byType(TextInputDialog), findsOneWidget);

        await enterNameAndConfirm(
          tester,
          'Gamma',
          shoppingList.lists.createDialog.confirm,
        );

        expect(inHeader(find.text('Gamma')), findsOneWidget);
      },
    );

    testWidgets(
      'a create that hits the list limit closes the dialog before it shows the message',
      (tester) async {
        final container = await openShoppingListTab(tester);
        final repository = container.read(shoppingListRepositoryProvider);
        for (var index = 0; index < maxOwnListsPerAccount - 1; index++) {
          await tester.runAsync(() => repository.createList('List $index'));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        await tester.tap(inHeader(find.text('List 0')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(shoppingList.lists.newList));
        await tester.pumpAndSettle();
        expect(find.byType(TextInputDialog), findsOneWidget);
        await tester.runAsync(() => repository.createList('Created elsewhere'));
        await tester.pumpAndSettle();

        await enterNameAndConfirm(
          tester,
          'Party',
          shoppingList.lists.createDialog.confirm,
        );

        expect(find.byType(TextInputDialog), findsNothing);
        expect(find.byType(ShoppingListSwitcherView), findsNothing);
        expect(
          find.text(
            shoppingList.limits.listsPerAccount(max: maxOwnListsPerAccount),
          ),
          findsOneWidget,
        );
        expect(await listNames(tester, container), isNot(contains('Party')));
      },
    );

    testWidgets('renaming a list shows the dialog on top of the switcher', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      await createShoppingList(tester, container, 'Alpha');
      await createShoppingList(tester, container, 'Beta');
      await openSwitcher(tester, 'Alpha');

      await tester.tap(
        find.byTooltip(shoppingList.lists.renameList(name: 'Beta')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextInputDialog), findsOneWidget);
      expect(find.byType(ShoppingListSwitcherView), findsOneWidget);

      await enterNameAndConfirm(
        tester,
        'Delta',
        shoppingList.lists.renameDialog.confirm,
      );

      expect(find.byType(TextInputDialog), findsNothing);
      expect(inSwitcher(find.text('Delta')), findsOneWidget);
      expect(inSwitcher(find.text('Beta')), findsNothing);
    });

    testWidgets(
      'without a list the title opens the switcher with only the entries to create and join a list',
      (tester) async {
        await openShoppingListTab(tester);

        await openSwitcher(tester, shoppingList.lists.headerTitle);

        expect(find.byType(ShoppingListSwitcherView), findsOneWidget);
        expect(find.text(shoppingList.lists.newList), findsOneWidget);
        expect(find.text(shoppingList.lists.joinList), findsOneWidget);
        expect(inSwitcher(find.byType(ListTile)), findsNothing);
      },
    );

    testWidgets('while loading the title has no tap action', (tester) async {
      disableAnimations(tester);
      await openShoppingListTab(tester, firstSyncCompleted: false);

      final header = tester.widget<HomeHeader>(find.byType(HomeHeader));

      expect(header.onTitleTap, isNull);
      expect(header.titleTapHint, isNull);
    });

    testWidgets('the opened list survives a restart of the app', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      await createShoppingList(tester, container, 'Alpha');
      await createShoppingList(tester, container, 'Beta');
      await openSwitcher(tester, 'Alpha');
      await tester.tap(inSwitcher(find.text('Beta')));
      await tester.pumpAndSettle();
      final database = container.read(appDatabaseProvider);
      final rememberedListId = container
          .read(sharedPreferencesProvider)
          .getString(PreferenceKeys.lastOpenedShoppingListId);

      await openShoppingListTab(
        tester,
        firstSyncCompleted: false,
        storedPreferences: {
          PreferenceKeys.lastOpenedShoppingListId: rememberedListId!,
        },
        database: database,
      );

      expect(inHeader(find.text('Beta')), findsOneWidget);
    });

    testWidgets('closing the switcher acknowledges a pending notice', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      final alphaId = await createShoppingList(tester, container, 'Alpha');
      await createShoppingList(tester, container, 'Beta');
      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => (database.delete(
          database.shoppingLists,
        )..where((table) => table.id.equals(alphaId))).go(),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(shoppingList.lists.unavailable(name: 'Alpha')),
        findsOneWidget,
      );

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(container.read(openedShoppingListProvider).notice, isNull);
      await openSwitcher(tester, 'Beta');
      expect(
        find.text(shoppingList.lists.unavailable(name: 'Alpha')),
        findsNothing,
      );
    });
  });
}
