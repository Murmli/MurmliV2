import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/shopping_list_scroll_provider.dart';
import 'package:app/app/features/shopping_list/views/entry/shopping_entry_field.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_section_toggle.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_circles.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/reduced_motion.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

const _fingerStep = 10.0;

ScrollPosition _listPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

Future<double> _scroll(WidgetTester tester, double fingerDistance) async {
  final position = _listPosition(tester);
  final pixelsBefore = position.pixels;
  final gesture = await tester.startGesture(
    tester.getCenter(find.byType(CustomScrollView)),
  );
  var remaining = fingerDistance.abs();
  while (remaining > 0) {
    final step = remaining < _fingerStep ? remaining : _fingerStep;
    await gesture.moveBy(Offset(0, fingerDistance.sign * step));
    await tester.pump();
    remaining -= step;
  }
  await gesture.up();
  await tester.pumpAndSettle();
  return position.pixels - pixelsBefore;
}

Future<double> scrollTowardEnd(WidgetTester tester, double distance) =>
    _scroll(tester, -distance);

Future<double> scrollTowardTop(WidgetTester tester, double distance) =>
    _scroll(tester, distance);

Finder _listName() => find.descendant(
  of: find.byType(HomeHeader),
  matching: find.text('Wocheneinkauf'),
);

double _topInList(WidgetTester tester, Finder finder) =>
    tester.getTopLeft(finder).dy -
    tester.getTopLeft(find.byType(CustomScrollView)).dy;

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final tabTitle = translations.home.tabs.shoppingList.title;
  final noListTitle = shoppingList.lists.headerTitle;

  Finder inHeader(Finder finder) =>
      find.descendant(of: find.byType(HomeHeader), matching: finder);

  group('ShoppingListHeader', () {
    testWidgets('while loading it shows the tab title without a subtitle', (
      tester,
    ) async {
      disableAnimations(tester);
      await openShoppingListTab(tester, firstSyncCompleted: false);

      expect(inHeader(find.text(tabTitle)), findsOneWidget);
      expect(inHeader(find.textContaining('offen')), findsNothing);
      expect(find.byTooltip(shoppingList.menu.tooltip), findsOneWidget);
    });

    testWidgets('without a list it shows Listen without a subtitle', (
      tester,
    ) async {
      await openShoppingListTab(tester);

      expect(inHeader(find.text(noListTitle)), findsOneWidget);
      expect(inHeader(find.textContaining('offen')), findsNothing);
      expect(find.byTooltip(shoppingList.menu.tooltip), findsOneWidget);
    });

    testWidgets('an opened list shows only its name without a count', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: ['Eier'],
      );

      expect(inHeader(find.text('Wocheneinkauf')), findsOneWidget);
      expect(inHeader(find.textContaining('offen')), findsNothing);
      expect(inHeader(find.text(tabTitle)), findsNothing);
    });

    testWidgets('the status line of an opened list starts directly below the '
        'options button', (tester) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );

      expect(
        tester.getTopLeft(find.byType(SyncStatusLine)).dy,
        tester.getBottomLeft(inHeader(find.byType(RoundIconButton))).dy,
      );
    });

    testWidgets('an unnamed list shows the default name', (tester) async {
      final container = await openShoppingListTab(tester);
      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => database
            .into(database.shoppingLists)
            .insert(ShoppingListsCompanion.insert(id: 'unnamed', name: '')),
      );
      await tester.pumpAndSettle();

      expect(inHeader(find.text(shoppingList.defaultName)), findsOneWidget);
    });

    testWidgets(
      'long pressing the name of an opened list opens the rename dialog with the name',
      (tester) async {
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: [],
        );

        await tester.longPress(_listName());
        await tester.pumpAndSettle();

        expect(
          find.text(shoppingList.lists.renameDialog.title),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.widgetWithText(TextField, 'Wocheneinkauf'),
          ),
          findsOneWidget,
        );
        expect(find.byType(ShoppingListSwitcherView), findsNothing);
      },
    );

    testWidgets(
      'long pressing the title without a list opens no rename dialog',
      (tester) async {
        await openShoppingListTab(tester);

        await tester.longPress(inHeader(find.text(noListTitle)));
        await tester.pumpAndSettle();

        expect(find.text(shoppingList.lists.renameDialog.title), findsNothing);
      },
    );
  });

  group('ShoppingListHeader of a shared list', () {
    Future<void> openListWithMembers(
      WidgetTester tester, {
      required List<({String name, String state})> others,
      String listName = 'Wocheneinkauf',
      bool networkAvailable = true,
    }) async {
      final container = await openShoppingListTab(
        tester,
        networkAvailable: networkAvailable,
      );
      final listId = await createShoppingList(tester, container, listName);
      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => database.batch(
          (batch) => batch.insertAll(database.syncMembers, [
            SyncMembersCompanion.insert(
              scopeId: listId,
              memberId: 'own-member',
              name: 'Zoe',
              role: 'owner',
              state: 'active',
              isOwn: true,
            ),
            for (final (index, other) in others.indexed)
              SyncMembersCompanion.insert(
                scopeId: listId,
                memberId: 'member-$index',
                name: other.name,
                role: 'member',
                state: other.state,
                isOwn: false,
              ),
          ]),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows a circle for each active member next to the name, also '
        'offline', (tester) async {
      final handle = tester.ensureSemantics();
      await openListWithMembers(
        tester,
        others: [(name: 'Anna', state: 'active')],
        networkAvailable: false,
      );

      expect(inHeader(find.text('A')), findsOneWidget);
      expect(inHeader(find.text('Z')), findsOneWidget);
      expect(find.bySemanticsLabel('Mitglieder: Anna, Zoe'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(ShoppingListMemberCircles)).dx,
        greaterThan(tester.getTopRight(_listName()).dx),
      );
      handle.dispose();
    });

    testWidgets('shows no circle when the others are only former members', (
      tester,
    ) async {
      await openListWithMembers(
        tester,
        others: [(name: 'Anna', state: 'former')],
      );

      expect(find.byType(ShoppingListMemberCircles), findsNothing);
    });

    for (final textScale in [1.0, 2.0]) {
      testWidgets('keeps the name readable in a small window at text scale '
          '$textScale and counts the members without a circle', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view
          ..physicalSize = const Size(320, 700)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final listName = 'Wocheneinkauf ' * 6;

        await openListWithMembers(
          tester,
          others: [
            for (var index = 0; index < 9; index++)
              (name: 'Annemarie ' * 5, state: 'active'),
          ],
          listName: listName,
        );

        expect(tester.takeException(), isNull);
        expect(inHeader(find.textContaining('+')), findsOneWidget);
        expect(
          tester.getSize(inHeader(find.text(listName.trim()))).width,
          greaterThan(100),
        );
      });
    }
  });

  group('ShoppingListHeader while the opened list scrolls', () {
    final statusLine = find.byType(SyncStatusLine);
    final entryField = find.byType(ShoppingEntryField);

    void expectOnlyStatusLineAtTop(WidgetTester tester) {
      expect(_listName().hitTestable(), findsNothing);
      expect(entryField.hitTestable(), findsNothing);
      expect(statusLine.hitTestable(), findsOneWidget);
      expect(_topInList(tester, statusLine), 0);
    }

    Future<double> openListAndHideHeader(WidgetTester tester) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: [for (var index = 0; index < 30; index++) 'Artikel $index'],
        checkedNames: [],
      );
      final headerHeight = tester.getSize(find.byType(HomeHeader)).height;
      expect(await scrollTowardEnd(tester, 600), greaterThan(headerHeight));
      expectOnlyStatusLineAtTop(tester);
      return headerHeight;
    }

    testWidgets('scrolling toward the end hides the header and the entry '
        'field, and the category header sticks to the status line', (
      tester,
    ) async {
      await openListAndHideHeader(tester);

      expect(
        tester.getTopLeft(find.byType(ShoppingSectionToggle).hitTestable()).dy,
        tester.getBottomLeft(statusLine).dy,
      );
    });

    testWidgets('scrolling toward the top by less than its height keeps the '
        'header hidden', (tester) async {
      final headerHeight = await openListAndHideHeader(tester);

      final change = await scrollTowardTop(tester, 50);

      expect(change, allOf(lessThan(0), greaterThan(-headerHeight)));
      expectOnlyStatusLineAtTop(tester);
    });

    testWidgets('scrolling toward the top by its height brings the header and '
        'the entry field back around the status line and its title opens the '
        'switcher', (tester) async {
      final headerHeight = await openListAndHideHeader(tester);

      final change = await scrollTowardTop(tester, headerHeight + 60);

      expect(change, lessThan(-headerHeight));
      expect(_listName().hitTestable(), findsOneWidget);
      expect(_topInList(tester, find.byType(HomeHeader)), 0);
      expect(_topInList(tester, statusLine), headerHeight);
      expect(entryField.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(entryField).dy - tester.getBottomLeft(statusLine).dy,
        AppSpacing.space4,
      );

      await tester.tap(inHeader(find.text('Wocheneinkauf')));
      await tester.pumpAndSettle();

      expect(find.byType(ShoppingListSwitcherView), findsOneWidget);
    });

    testWidgets('the options button opens the menu after the header came '
        'back', (tester) async {
      final headerHeight = await openListAndHideHeader(tester);
      await scrollTowardTop(tester, headerHeight + 60);

      await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
      await tester.pumpAndSettle();

      expect(find.text(shoppingList.menu.rename), findsOneWidget);
    });

    testWidgets('typing in a scrolled list keeps its position and the entry '
        'field below the status line', (tester) async {
      final headerHeight = await openListAndHideHeader(tester);
      await scrollTowardTop(tester, headerHeight + 60);
      final pixelsBefore = _listPosition(tester).pixels;
      expect(pixelsBefore, greaterThan(200));

      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Milch');
      await tester.pumpAndSettle();

      expect(_listPosition(tester).pixels, pixelsBefore);
      expect(entryField.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(entryField).dy - tester.getBottomLeft(statusLine).dy,
        AppSpacing.space4,
      );
    });

    testWidgets('opening another list after scrolling far down starts it at '
        'the top with its header visible', (tester) async {
      final itemNames = [
        for (var index = 0; index < 40; index++) 'Artikel $index',
      ];
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: itemNames,
        checkedNames: [],
      );
      await scrollTowardEnd(tester, 1200);
      expect(_listPosition(tester).pixels, greaterThan(600));
      final otherListId = await createShoppingList(
        tester,
        container,
        'Getränkemarkt',
      );
      await tester.runAsync(
        () => container.read(shoppingItemRepositoryProvider).addItems(
          otherListId,
          [
            for (final name in itemNames)
              NewShoppingItem(
                name: name,
                category: MarketCategory.miscellaneous,
              ),
          ],
          language: 'de',
        ),
      );
      await tester.pumpAndSettle();

      container.read(openedShoppingListProvider.notifier).open(otherListId);
      await tester.pumpAndSettle();

      expect(_listPosition(tester).pixels, 0);
      expect(container.read(shoppingListScrolledAwayProvider), isFalse);
      expect(_listPosition(tester).maxScrollExtent, greaterThan(600));
      expect(
        inHeader(find.text('Getränkemarkt')).hitTestable(),
        findsOneWidget,
      );
      expect(entryField.hitTestable(), findsOneWidget);
    });
  });
}
