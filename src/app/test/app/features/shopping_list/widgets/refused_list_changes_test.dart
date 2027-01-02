import 'package:app/app/core/account_status/account_rights_provider.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/providers/items/held_checked_items_provider.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/features/shopping_list/views/sharing/invitation_scan_view.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../../helpers/fakes/mobile_scanner.dart';
import '../../../../helpers/shopping_list/shopping_list_tab.dart';

typedef _Attempt = Future<void> Function(WidgetTester tester);

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final item = shoppingList.item;
  final menu = shoppingList.menu;
  final hint = find.byType(ConfirmationDialog);
  final entryField = find.byType(TextField);

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  _Attempt fromMenuOf(String itemName, String entry) => (tester) async {
    await tapAndSettle(tester, find.text(itemName));
    expect(hint, findsNothing);
    await tapAndSettle(tester, find.text(entry));
  };

  _Attempt fromListMenu(String entry) => (tester) async {
    await tapAndSettle(tester, find.byTooltip(menu.tooltip));
    expect(hint, findsNothing);
    await tapAndSettle(tester, find.text(entry));
  };

  Finder listTitle(String name) =>
      find.descendant(of: find.byType(HomeHeader), matching: find.text(name));

  _Attempt fromSwitcher(Finder Function() entry) => (tester) async {
    await tapAndSettle(tester, listTitle('Wocheneinkauf'));
    expect(hint, findsNothing);
    await tapAndSettle(tester, entry());
  };

  void expectOnlyTheHint() {
    expect(
      find.descendant(
        of: hint,
        matching: find.text(translations.accountRestriction.titles.write),
      ),
      findsOneWidget,
    );
    expect(hint, findsOneWidget);
    expect(find.byType(TextInputDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  }

  Future<void> closeHint(WidgetTester tester) => tapAndSettle(
    tester,
    find.descendant(
      of: hint,
      matching: find.text(translations.accountRestriction.close),
    ),
  );

  List<(String, bool)> shownItems(WidgetTester tester) => [
    for (final row in tester.widgetList<ShoppingItemRow>(
      find.byType(ShoppingItemRow),
    ))
      (row.item.name, row.item.checked),
  ];

  Future<ProviderContainer> openReadOnlyList(
    WidgetTester tester, {
    List<String> openNames = const ['Joghurt'],
    List<String> checkedNames = const ['Eier'],
  }) async {
    final container = await openShoppingListTabWithItems(
      tester,
      openNames: openNames,
      checkedNames: checkedNames,
      isCheckedSectionExpanded: true,
    );
    await storeAccountStatus(tester, container, readOnlyStatus);
    return container;
  }

  Future<List<String>> queuedKinds(
    WidgetTester tester,
    ProviderContainer container,
  ) => readSyncCommandKinds(tester, container.read(appDatabaseProvider));

  Future<void> expectRefused(
    WidgetTester tester,
    ProviderContainer container,
    _Attempt attempt,
  ) async {
    final semantics = tester.ensureSemantics();
    final itemsBefore = shownItems(tester);
    final queuedBefore = await queuedKinds(tester, container);

    await attempt(tester);
    await tester.pumpAndSettle();

    expectOnlyTheHint();
    expect(shownItems(tester), itemsBefore);

    await closeHint(tester);
    await settleShoppingWrite(tester);

    expect(hint, findsNothing);
    expect(shownItems(tester), itemsBefore);
    expect(await queuedKinds(tester, container), queuedBefore);
    semantics.dispose();
  }

  group('an item of an account that may not write', () {
    final attempts = <String, _Attempt>{
      'checking': (tester) => tester.tap(
        find.bySemanticsLabel(shoppingList.checkItem(name: 'Joghurt')),
      ),
      'unchecking': (tester) => tester.tap(
        find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Eier')),
      ),
      'swiping right': (tester) =>
          tester.drag(find.text('Joghurt'), const Offset(400, 0)),
      'swiping left': (tester) =>
          tester.drag(find.text('Joghurt'), const Offset(-400, 0)),
      'deleting with a screen reader': (tester) async =>
          tester.semantics.customAction(
            find.semantics.byLabel('Joghurt'),
            CustomSemanticsAction(label: item.delete),
          ),
      'a long press': (tester) => tester.longPress(find.text('Joghurt')),
      'edit in the menu': fromMenuOf('Joghurt', item.edit),
      'change category in the menu': fromMenuOf('Joghurt', item.changeCategory),
      'delete in the menu': fromMenuOf('Joghurt', item.delete),
    };
    for (final MapEntry(key: name, value: attempt) in attempts.entries) {
      testWidgets('$name opens only the hint and leaves the item', (
        tester,
      ) async {
        final container = await openReadOnlyList(tester);

        await expectRefused(tester, container, attempt);

        expect(find.byType(BottomSheet), findsNothing);
      });
    }

    testWidgets('checking never shows the item as checked', (tester) async {
      final semantics = tester.ensureSemantics();
      final container = await openReadOnlyList(tester);

      await tester.tap(
        find.bySemanticsLabel(shoppingList.checkItem(name: 'Joghurt')),
      );

      expect(container.read(heldCheckedItemsProvider), isEmpty);
      await tester.pumpAndSettle();
      semantics.dispose();
    });
  });

  group('a list of an account that may not write', () {
    final attempts = <String, _Attempt>{
      'creating from the switcher': fromSwitcher(
        () => find.text(shoppingList.lists.newList),
      ),
      'renaming from the header': (tester) =>
          tester.longPress(listTitle('Wocheneinkauf')),
      'renaming from the menu': fromListMenu(menu.rename),
      'renaming from the switcher': fromSwitcher(
        () => find.byTooltip(
          shoppingList.lists.renameList(name: 'Wocheneinkauf'),
        ),
      ),
      'clearing': fromListMenu(menu.deleteAll),
      'removing the checked items': fromListMenu(menu.deleteChecked),
      'adding sample items': fromListMenu(menu.addSampleItems),
      'filling up': fromListMenu(menu.fillList(max: maxItemsPerList)),
    };
    for (final MapEntry(key: name, value: attempt) in attempts.entries) {
      testWidgets('$name opens only the hint and changes nothing', (
        tester,
      ) async {
        await expectRefused(tester, await openReadOnlyList(tester), attempt);
      });
    }

    testWidgets(
      'removing the checked items from the all done notice opens only the hint',
      (tester) async {
        await expectRefused(
          tester,
          await openReadOnlyList(tester, openNames: []),
          (tester) =>
              tester.tap(find.text(shoppingList.allChecked.removeChecked)),
        );
      },
    );

    testWidgets('creating the first list opens only the hint', (tester) async {
      final container = await openShoppingListTab(tester);
      await storeAccountStatus(tester, container, readOnlyStatus);

      await expectRefused(
        tester,
        container,
        (tester) => tester.tap(find.text(shoppingList.lists.noList.create)),
      );
    });

    testWidgets('deleting the own list works without the hint', (tester) async {
      await openReadOnlyList(tester);

      await fromListMenu(menu.deleteList)(tester);
      expect(
        find.text(menu.deleteListDialog.title(name: 'Wocheneinkauf')),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(of: hint, matching: find.byType(FilledButton)),
      );
      await settleShoppingWrite(tester);

      expect(hint, findsNothing);
      expect(find.text(shoppingList.lists.noList.title), findsOneWidget);
    });

    testWidgets('joining a list works without the hint', (tester) async {
      FakeCamera.install();
      await openReadOnlyList(tester);

      await tapAndSettle(tester, listTitle('Wocheneinkauf'));
      await tester.tap(find.text(shoppingList.lists.joinList));
      await pumpBounded(tester, maximum: const Duration(seconds: 1));

      expect(hint, findsNothing);
      expect(find.byType(InvitationScanView), findsOneWidget);
    });
  });

  group('the entry field of an account that may not write', () {
    testWidgets('a tap opens the hint without a keyboard', (tester) async {
      final container = await openReadOnlyList(tester);

      await expectRefused(
        tester,
        container,
        (tester) => tester.tap(entryField),
      );

      expect(tester.testTextInput.isVisible, isFalse);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isFalse,
      );
    });

    testWidgets('typed text stays when the right disappears and is sent once '
        'it is back', (tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: [],
        checkedNames: [],
      );
      await tester.enterText(entryField, 'Milch');
      await storeAccountStatus(tester, container, readOnlyStatus);
      expect(tester.testTextInput.isVisible, isFalse);

      await expectRefused(
        tester,
        container,
        (tester) => tester.tap(find.byIcon(Symbols.arrow_upward_rounded)),
      );
      expect(tester.widget<TextField>(entryField).controller!.text, 'Milch');

      await storeAccountStatus(tester, container, subscriptionStatus);
      await tester.tap(find.byIcon(Symbols.arrow_upward_rounded));
      await settleShoppingWrite(tester);

      expect(await storedItemNames(tester, container), ['Milch']);
    });
  });

  group('taking back what is still held', () {
    Future<ProviderContainer> openHeldList(WidgetTester tester) =>
        openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
          clock: clock,
        );

    Future<void> loseTheRight(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      await storeAccountStatus(
        tester,
        container,
        readOnlyStatus,
        settle: false,
      );
      expect(container.read(accountRightsProvider).mayWrite, isFalse);
    }

    testWidgets('a fresh check can be taken back without the hint', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final container = await openHeldList(tester);
      await tester.tap(
        find.bySemanticsLabel(shoppingList.checkItem(name: 'Joghurt')),
      );
      await settleShoppingWrite(tester, advanceTime: false);
      await loseTheRight(tester, container);

      await tester.tap(
        find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Joghurt')),
      );
      await settleShoppingWrite(tester, advanceTime: false);
      await tester.pump(checkCommandHold);
      await tester.pumpAndSettle();

      expect(hint, findsNothing);
      expect(
        find.bySemanticsLabel(shoppingList.checkItem(name: 'Joghurt')),
        findsOneWidget,
      );
      expect(await queuedKinds(tester, container), everyElement('create'));
      semantics.dispose();
    });

    testWidgets('a fresh deletion can be undone without the hint', (
      tester,
    ) async {
      final container = await openHeldList(tester);
      await swipeAwayShoppingItem(tester, 'Joghurt');
      await loseTheRight(tester, container);

      await undoShoppingDeletion(tester);

      expect(hint, findsNothing);
      expect(
        await storedItemNames(tester, container),
        unorderedEquals(['Joghurt', 'Brot']),
      );
    });

    testWidgets('undoing a deletion the server already knows opens the hint', (
      tester,
    ) async {
      final container = await openHeldList(tester);
      await swipeAwayShoppingItem(tester, 'Joghurt');
      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => (database.delete(
          database.syncCommands,
        )..where((command) => command.kind.equals('delete'))).go(),
      );
      await loseTheRight(tester, container);

      await undoShoppingDeletion(tester);

      expectOnlyTheHint();
      expect(await storedItemNames(tester, container), ['Brot']);
    });
  });
}
