import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/flavor/app_endpoints.dart';
import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/shopping_list_screen_state_provider.dart';
import 'package:app/app/features/shopping_list/shopping_category_order_page.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/invite/invite_sheet.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/members/members_sheet.dart';
import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final menu = shoppingList.menu;
  final developmentEndpoints = appEndpointsProvider.overrideWithValue(
    AppEndpoints.of(Flavor.development, TargetPlatform.android),
  );
  final developmentLabel = menu.sectionDevelopment;

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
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

  Future<List<ShoppingItem>> storedItems(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final listId = container.read(openedShoppingListProvider).listId!;
    final items = await tester.runAsync(
      () => container.read(shoppingItemsProvider(listId).future),
    );
    return items!;
  }

  Future<void> tapDebugEntry(WidgetTester tester, String title) async {
    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await settleShoppingWrite(tester);
  }

  String openedListName(ProviderContainer container) => (container.read(
    shoppingListScreenStateProvider,
  ) as ShoppingListScreenOpened).name;

  Future<void> becomeMemberOnly(
    WidgetTester tester,
    ProviderContainer container,
    String listId,
  ) async {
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
  }

  Future<void> joinOtherMember(
    WidgetTester tester,
    ProviderContainer container,
    String listId,
  ) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(
      () => database
          .into(database.syncMembers)
          .insert(
            SyncMembersCompanion.insert(
              scopeId: listId,
              memberId: 'other-member',
              name: 'Ben',
              role: 'member',
              state: 'active',
              isOwn: false,
            ),
          ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> syncInItem(
    WidgetTester tester,
    ProviderContainer container,
    String listId,
    String name,
  ) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(
      () => database
          .into(database.shoppingListItems)
          .insert(
            ShoppingListItemsCompanion.insert(
              id: 'synced-$name',
              scopeId: listId,
              name: name,
              category: 'miscellaneous',
              language: 'de',
              createdAt: 1,
              changedAt: 1,
            ),
          ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> syncInName(
    WidgetTester tester,
    ProviderContainer container,
    String listId,
    String name,
  ) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(
      () =>
          (database.update(database.shoppingLists)
                ..where((list) => list.id.equals(listId)))
              .write(ShoppingListsCompanion(name: Value(name))),
    );
    await tester.pumpAndSettle();
  }

  group('openShoppingListMenu', () {
    testWidgets('an own list offers all seven entries', (tester) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: ['Eier'],
      );

      await openMenu(tester);

      for (final title in [
        menu.share,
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
      'a list the account is only a member of offers neither to share nor to '
      'delete it',
      (tester) async {
        final container = await openShoppingListTab(tester);
        final listId = await createShoppingList(
          tester,
          container,
          'Wocheneinkauf',
        );
        await becomeMemberOnly(tester, container, listId);

        await openMenu(tester);

        expect(find.text(menu.rename), findsOneWidget);
        expect(find.text(menu.share), findsNothing);
        expect(find.text(menu.deleteList), findsNothing);
      },
    );

    testWidgets('an own list that is shared already does not offer to share '
        'it, also when that happens while the menu is open', (tester) async {
      final container = await openShoppingListTab(tester);
      final listId = await createShoppingList(
        tester,
        container,
        'Wocheneinkauf',
      );
      await openMenu(tester);
      await joinOtherMember(tester, container, listId);

      await tester.tap(find.text(menu.share));
      await tester.pumpAndSettle();
      expect(find.byType(InviteSheet), findsNothing);
      await openMenu(tester);

      expect(find.text(menu.share), findsNothing);
      expect(find.text(menu.deleteList), findsOneWidget);
      await tester.tap(find.text(menu.members));
      await tester.pumpAndSettle();
      expect(find.byType(MembersSheet), findsOneWidget);
    });

    testWidgets('choosing "${menu.members}" after another list was opened does '
        'nothing', (tester) async {
      final container = await openShoppingListTab(tester);
      final listId = await createShoppingList(
        tester,
        container,
        'Wocheneinkauf',
      );
      final betaId = await createShoppingList(tester, container, 'Beta');
      await joinOtherMember(tester, container, listId);
      container.read(openedShoppingListProvider.notifier).open(listId);
      await tester.pumpAndSettle();
      await openMenu(tester);
      container.read(openedShoppingListProvider.notifier).open(betaId);
      await tester.pumpAndSettle();

      await tester.tap(find.text(menu.members));
      await tester.pumpAndSettle();

      expect(find.byType(MembersSheet), findsNothing);
    });

    testWidgets('removing the checked items closes the menu, asks nothing, '
        'keeps the open items and offers to undo with the count', (
      tester,
    ) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: ['Eier', 'Milch', 'Brot'],
      );
      await openMenu(tester);

      await tester.tap(find.text(menu.deleteChecked));
      await settleShoppingWrite(tester);

      expect(find.text(menu.rename), findsNothing);
      expect(find.byType(DialogFrame), findsNothing);
      expect(await storedNames(tester, container), ['Joghurt']);
      expect(find.text(shoppingList.deletion.removed(n: 3)), findsOneWidget);
    });

    testWidgets('undoing the removal of the checked items restores them '
        'checked', (tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: ['Eier', 'Milch'],
      );
      await openMenu(tester);
      await tester.tap(find.text(menu.deleteChecked));
      await settleShoppingWrite(tester);

      await undoShoppingDeletion(tester);

      final items = await storedItems(tester, container);
      expect(
        {for (final item in items) item.name: item.checked},
        {'Joghurt': false, 'Eier': true, 'Milch': true},
      );
    });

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

    testWidgets(
      'an item added while deleting all items asks for confirmation stays in the list',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: ['Eier'],
        );
        await openMenu(tester);
        await tester.tap(find.text(menu.deleteAll));
        await tester.pumpAndSettle();

        final listId = container.read(openedShoppingListProvider).listId!;
        await tester.runAsync(
          () => container.read(shoppingItemRepositoryProvider).addItems(
            listId,
            const [
              NewShoppingItem(
                name: 'Butter',
                category: MarketCategory.miscellaneous,
              ),
            ],
            language: 'de',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Butter'), findsOneWidget);
        await tester.tap(
          find.widgetWithText(FilledButton, menu.deleteAllDialog.confirm(n: 2)),
        );
        await settleShoppingWrite(tester);

        expect(await storedNames(tester, container), ['Butter']);
      },
    );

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

    group('follow-ups read the list when they run', () {
      testWidgets(
        'clearing the list also removes an item synced in while the menu was open',
        (tester) async {
          final container = await openShoppingListTabWithItems(
            tester,
            openNames: ['Joghurt'],
            checkedNames: ['Eier'],
          );
          final listId = container.read(openedShoppingListProvider).listId!;
          await openMenu(tester);
          await syncInItem(tester, container, listId, 'Brot');

          await tester.tap(find.text(menu.deleteAll));
          await tester.pumpAndSettle();
          await tester.tap(
            find.widgetWithText(
              FilledButton,
              menu.deleteAllDialog.confirm(n: 3),
            ),
          );
          await settleShoppingWrite(tester);

          expect(await storedNames(tester, container), isEmpty);
        },
      );

      testWidgets(
        'renaming starts from a name synced in while the menu was open',
        (tester) async {
          final container = await openShoppingListTabWithItems(
            tester,
            openNames: ['Joghurt'],
            checkedNames: [],
          );
          final listId = container.read(openedShoppingListProvider).listId!;
          await openMenu(tester);
          await syncInName(tester, container, listId, 'Party');

          await tester.tap(find.text(menu.rename));
          await tester.pumpAndSettle();

          final field = tester.widget<TextField>(
            find.descendant(
              of: find.byType(TextInputDialog),
              matching: find.byType(TextField),
            ),
          );
          expect(field.controller!.text, 'Party');
        },
      );

      for (final title in [
        menu.deleteChecked,
        menu.deleteAll,
        menu.rename,
        menu.share,
        menu.deleteList,
      ]) {
        testWidgets(
          'choosing "$title" after another list was opened does nothing',
          (tester) async {
            final container = await openShoppingListTabWithItems(
              tester,
              openNames: ['Joghurt'],
              checkedNames: ['Eier'],
            );
            final listId = container.read(openedShoppingListProvider).listId!;
            final betaId = await createShoppingList(tester, container, 'Beta');
            await openMenu(tester);
            container.read(openedShoppingListProvider.notifier).open(betaId);
            await tester.pumpAndSettle();

            await tester.tap(find.text(title));
            await tester.pumpAndSettle();

            expect(find.byType(DialogFrame), findsNothing);
            expect(find.byType(InviteSheet), findsNothing);
            final database = container.read(appDatabaseProvider);
            final rows = await tester.runAsync(
              () => (database.select(
                database.shoppingListItems,
              )..where((item) => item.scopeId.equals(listId))).get(),
            );
            expect([
              for (final row in rows!) row.name,
            ], unorderedEquals(['Joghurt', 'Eier']));
          },
        );
      }

      testWidgets(
        'deleting the list does nothing once the account no longer owns it',
        (tester) async {
          final container = await openShoppingListTabWithItems(
            tester,
            openNames: ['Joghurt'],
            checkedNames: [],
          );
          final listId = container.read(openedShoppingListProvider).listId!;
          await openMenu(tester);
          await becomeMemberOnly(tester, container, listId);

          await tester.tap(find.text(menu.deleteList));
          await tester.pumpAndSettle();

          expect(find.byType(DialogFrame), findsNothing);
          expect(container.read(openedShoppingListProvider).listId, listId);
        },
      );
    });

    testWidgets('without a list the stub menu offers the settings', (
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

    group('debug section', () {
      testWidgets(
        'in a debug build it is the last section and adds the sample items',
        (tester) async {
          final container = await openShoppingListTabWithItems(
            tester,
            openNames: ['Joghurt'],
            checkedNames: [],
          );
          await openMenu(tester);

          expect(
            tester.getTopLeft(find.text(developmentLabel)).dy,
            greaterThan(tester.getTopLeft(find.text(menu.rename)).dy),
          );
          expect(
            tester.getTopLeft(find.text(developmentLabel)).dy,
            greaterThan(
              tester.getTopLeft(find.text(translations.settings.title)).dy,
            ),
          );
          await tapDebugEntry(tester, menu.addSampleItems);

          final items = await storedItems(tester, container);
          expect(items, hasLength(17));
          expect(
            [for (final item in items.where((item) => item.checked)) item.name],
            unorderedEquals([
              shoppingList.samples.bananas,
              shoppingList.samples.milk,
            ]),
          );
          expect(
            items.where(
              (item) =>
                  item.recipeLink?.recipeName ==
                  shoppingList.samples.recipeName,
            ),
            hasLength(5),
          );
          expect(find.text(developmentLabel), findsNothing);
        },
      );

      testWidgets('filling the list brings it to 1,000 items', (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: [],
        );
        await openMenu(tester);

        expect(find.text('Liste auf 1.000 Artikel auffüllen'), findsOneWidget);
        await tapDebugEntry(tester, menu.fillList(max: maxItemsPerList));

        expect(await storedItems(tester, container), hasLength(1000));
      });

      testWidgets('at 990 items adding samples shows the limit message and '
          'adds nothing', (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: [
            for (var number = 0; number < 990; number++) 'Artikel $number',
          ],
          checkedNames: [],
        );
        await openMenu(tester);

        await tapDebugEntry(tester, menu.addSampleItems);

        expect(
          find.text(shoppingList.limits.itemsPerList(max: maxItemsPerList)),
          findsOneWidget,
        );
        expect(await storedItems(tester, container), hasLength(990));
      });

      testWidgets('without a list the stub menu shows both entries disabled', (
        tester,
      ) async {
        await openShoppingListTab(tester);

        await openMenu(tester);

        expect(find.text(developmentLabel), findsOneWidget);
        for (final title in [
          menu.addSampleItems,
          menu.fillList(max: maxItemsPerList),
        ]) {
          expect(
            tester
                .widget<ListTile>(
                  find.ancestor(
                    of: find.text(title),
                    matching: find.byType(ListTile),
                  ),
                )
                .enabled,
            isFalse,
            reason: title,
          );
        }
      });

      for (final (debugBuild, flavor, shown) in [
        (false, Flavor.local, true),
        (false, Flavor.development, true),
        (false, Flavor.production, false),
      ]) {
        final scenario =
            'with debugBuild $debugBuild and flavor ${flavor.name} the section '
            'is ${shown ? 'shown' : 'hidden'}';

        testWidgets('$scenario in the full menu', (tester) async {
          final container = await openShoppingListTab(
            tester,
            debugBuild: debugBuild,
            flavor: flavor,
            overrides: [developmentEndpoints],
          );
          await createShoppingList(tester, container, 'Wocheneinkauf');

          await openMenu(tester);

          expect(
            find.text(developmentLabel),
            shown ? findsOneWidget : findsNothing,
          );
        });

        testWidgets('$scenario in the stub menu', (tester) async {
          await openShoppingListTab(
            tester,
            debugBuild: debugBuild,
            flavor: flavor,
            overrides: [developmentEndpoints],
          );

          await openMenu(tester);

          expect(
            find.text(developmentLabel),
            shown ? findsOneWidget : findsNothing,
          );
        });
      }
    });
  });
}
