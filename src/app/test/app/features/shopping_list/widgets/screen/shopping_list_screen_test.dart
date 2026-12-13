import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/features/shopping_list/providers/items/deletion_undo_queue_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_category_group_section.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_checked_section.dart';
import 'package:app/app/ui_kit/components/inputs/progress_pill.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/haptics.dart';
import '../../../../../helpers/reduced_motion.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final deletion = shoppingList.deletion;
  final examples = shoppingList.entry.examples;
  const maximumItemsPerList = 1000;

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

  Future<void> completeWriteWithoutTime(WidgetTester tester) async {
    for (var round = 0; round < 5; round++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
  }

  Future<void> check(WidgetTester tester, String name) async {
    await tester.tap(find.bySemanticsLabel(shoppingList.checkItem(name: name)));
    await completeWriteWithoutTime(tester);
  }

  Finder inOpenGroup(String name) => find.descendant(
    of: find.byType(ShoppingCategoryGroupSection),
    matching: find.text(name),
  );

  Finder inCheckedSection(String name) => find.descendant(
    of: find.byType(ShoppingCheckedSection),
    matching: find.text(name),
  );

  Future<void> swipeAway(WidgetTester tester, String name) async {
    await tester.drag(find.text(name), const Offset(-400, 0));
    await settleShoppingWrite(tester);
  }

  String shownExample() => examples.singleWhere(
    (example) => find.text(example).evaluate().isNotEmpty,
  );

  String nextExample(String example) =>
      examples[(examples.indexOf(example) + 1) % examples.length];

  Future<void> undo(WidgetTester tester) async {
    await tester.tap(find.text(deletion.undo));
    await settleShoppingWrite(tester);
  }

  group('ShoppingListScreen', () {
    testWidgets(
      'before the first sync only the loading state is announced without the entry field',
      (tester) async {
        disableAnimations(tester);
        await openShoppingListTab(tester, firstSyncCompleted: false);

        expect(
          find.bySemanticsLabel(shoppingList.loading.title),
          findsOneWidget,
        );
        expect(find.byType(TextField), findsNothing);
        expect(find.text(shoppingList.loading.offline), findsNothing);
      },
    );

    testWidgets(
      'before the first sync without a network the loading state explains that the list appears once online',
      (tester) async {
        await openShoppingListTab(
          tester,
          firstSyncCompleted: false,
          networkAvailable: false,
        );

        expect(find.text(shoppingList.loading.offlineTitle), findsOneWidget);
        expect(find.text(shoppingList.loading.offline), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
      },
    );

    testWidgets(
      'after the first sync without a list the hint shows and creating a list opens it with the entry field',
      (tester) async {
        final container = await openShoppingListTab(tester);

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
        await settleShoppingWrite(tester);

        expect(find.text(shoppingList.lists.noList.title), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
        expect(container.read(openedShoppingListProvider).listId, isNotNull);
      },
    );

    testWidgets('submitting text that adds an item plays a light impact', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      await createShoppingList(tester, container, 'Wocheneinkauf');
      final haptics = recordHaptics(tester);

      await tester.enterText(find.byType(TextField).first, 'Milch');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settleShoppingWrite(tester);

      expect(haptics, ['HapticFeedbackType.lightImpact']);
    });

    testWidgets(
      'submitting text on a list with 1,000 items shows the full list message, plays a heavy impact and adds nothing',
      (tester) async {
        final container = await openShoppingListTab(tester);
        final listId = await createShoppingList(
          tester,
          container,
          'Wocheneinkauf',
        );
        await fillList(tester, container, listId, maximumItemsPerList);
        final haptics = recordHaptics(tester);

        await tester.enterText(find.byType(TextField).first, 'Milch');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await settleShoppingWrite(tester);

        expect(
          find.text(shoppingList.limits.itemsPerList(max: maxItemsPerList)),
          findsOneWidget,
        );
        expect(haptics, ['HapticFeedbackType.heavyImpact']);
        final items = await tester.runAsync(
          () => container.read(shoppingItemsProvider(listId).future),
        );
        expect(items, hasLength(maximumItemsPerList));
      },
    );

    testWidgets(
      'a list filled to 1,000 items builds a bounded number of rows and the progress pill counts every item',
      (tester) async {
        final container = await openShoppingListTab(tester);
        final listId = await createShoppingList(
          tester,
          container,
          'Wocheneinkauf',
        );

        await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
        await tester.pumpAndSettle();
        final fillEntry = find.text(
          shoppingList.menu.fillList(max: maxItemsPerList),
        );
        await tester.ensureVisible(fillEntry);
        await tester.pumpAndSettle();
        await tester.tap(fillEntry);
        await settleShoppingWrite(tester);

        final items = await tester.runAsync(
          () => container.read(shoppingItemsProvider(listId).future),
        );
        final progressPill = tester.widget<ProgressPill>(
          find.byType(ProgressPill),
        );
        expect(items, hasLength(maximumItemsPerList));
        expect(
          (progressPill.checkedCount, progressPill.totalCount),
          (items!.where((item) => item.checked).length, maximumItemsPerList),
        );
        expect(
          tester
              .widgetList(find.byType(ShoppingItemRow, skipOffstage: false))
              .length,
          allOf(greaterThan(0), lessThan(60)),
        );
      },
    );

    testWidgets('editing an item through the item menu saves the new name', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );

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
      await settleShoppingWrite(tester);

      expect(find.text('Joghurt natur'), findsOneWidget);
      expect(find.text('Joghurt'), findsNothing);
      expect(find.text(shoppingList.editor.title), findsNothing);
    });

    testWidgets(
      'deleting an item through the item menu removes the row and offers to undo it by name',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );

        await tester.tap(find.text('Joghurt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(shoppingList.item.delete));
        await settleShoppingWrite(tester);

        expect(find.text(deletion.single(name: 'Joghurt')), findsOneWidget);
        expect(await storedNames(tester, container), ['Brot']);

        await undo(tester);

        expect(
          await storedNames(tester, container),
          unorderedEquals(['Brot', 'Joghurt']),
        );
      },
    );

    testWidgets(
      'deleting an item in the editor closes it, removes the row and offers to undo it',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );

        await tester.longPress(find.text('Joghurt'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(TextButton, shoppingList.editor.delete),
        );
        await settleShoppingWrite(tester);

        expect(find.text(shoppingList.editor.title), findsNothing);
        expect(find.text(deletion.single(name: 'Joghurt')), findsOneWidget);
        expect(await storedNames(tester, container), ['Brot']);

        await undo(tester);

        expect(
          await storedNames(tester, container),
          unorderedEquals(['Brot', 'Joghurt']),
        );
      },
    );

    testWidgets('swiping a row removes the item', (tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );

      await tester.drag(find.text('Joghurt'), const Offset(-400, 0));
      await settleShoppingWrite(tester);

      expect(await storedNames(tester, container), ['Brot']);
      expect(find.text('Joghurt'), findsNothing);
    });

    testWidgets(
      'swiping a row offers to undo the deletion and undoing restores the item',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );

        await swipeAway(tester, 'Joghurt');

        expect(find.text(deletion.single(name: 'Joghurt')), findsOneWidget);

        await undo(tester);

        expect(
          await storedNames(tester, container),
          unorderedEquals(['Brot', 'Joghurt']),
        );
        expect(find.text('Joghurt'), findsOneWidget);
      },
    );

    testWidgets(
      'two deletions within the undo time count both and undoing restores both',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot', 'Eier'],
          checkedNames: [],
        );

        await swipeAway(tester, 'Joghurt');
        await swipeAway(tester, 'Brot');

        expect(find.text(deletion.multiple(count: 2)), findsOneWidget);
        expect(find.text(deletion.single(name: 'Joghurt')), findsNothing);

        await undo(tester);

        expect(
          await storedNames(tester, container),
          unorderedEquals(['Eier', 'Joghurt', 'Brot']),
        );
      },
    );

    testWidgets(
      'after the undo time the deletion stays final and a later undo restores only the later deletion',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot', 'Eier'],
          checkedNames: [],
        );

        await swipeAway(tester, 'Joghurt');
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsNothing);
        expect(container.read(deletionUndoQueueProvider).itemsBefore, isEmpty);

        await swipeAway(tester, 'Brot');

        expect(find.text(deletion.single(name: 'Brot')), findsOneWidget);

        await undo(tester);

        expect(
          await storedNames(tester, container),
          unorderedEquals(['Eier', 'Brot']),
        );
      },
    );

    testWidgets(
      'a checked item stays in its group for a moment, then moves into the checked section',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
          isCheckedSectionExpanded: true,
        );

        await check(tester, 'Joghurt');
        await tester.pump(const Duration(seconds: 1));

        expect(inOpenGroup('Joghurt'), findsOneWidget);
        expect(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Joghurt')),
          findsOneWidget,
        );

        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(inCheckedSection('Joghurt'), findsOneWidget);
        expect(
          find.text(shoppingList.checkedSection(count: 1)),
          findsOneWidget,
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'tapping a held item again opens it, it stays in its group and no command is left for the server',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
          isCheckedSectionExpanded: true,
        );

        await check(tester, 'Joghurt');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Joghurt')),
        );
        await completeWriteWithoutTime(tester);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(inOpenGroup('Joghurt'), findsOneWidget);
        expect(inCheckedSection('Joghurt'), findsNothing);
        expect(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Joghurt')),
          findsOneWidget,
        );
        final database = container.read(appDatabaseProvider);
        final commands = await tester.runAsync(
          () => database.select(database.syncCommands).get(),
        );
        expect([
          for (final command in commands!) command.kind,
        ], everyElement('create'));
        semantics.dispose();
      },
    );

    testWidgets(
      'a second tap while an item is still being checked is ignored, so the next tap opens it and no command is left for the server',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
          isCheckedSectionExpanded: true,
        );
        final checkYoghurt = find.bySemanticsLabel(
          shoppingList.checkItem(name: 'Joghurt'),
        );

        await tester.tap(checkYoghurt);
        await tester.tap(checkYoghurt);
        await completeWriteWithoutTime(tester);
        await tester.tap(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Joghurt')),
        );
        await completeWriteWithoutTime(tester);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(inOpenGroup('Joghurt'), findsOneWidget);
        expect(inCheckedSection('Joghurt'), findsNothing);
        final database = container.read(appDatabaseProvider);
        final commands = await tester.runAsync(
          () => database.select(database.syncCommands).get(),
        );
        expect([
          for (final command in commands!) command.kind,
        ], everyElement('create'));
        semantics.dispose();
      },
    );

    testWidgets(
      'a tap on a checked item before the list shows it as checked opens it again and leaves no command for the server',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
          isCheckedSectionExpanded: true,
        );
        final checkYoghurt = find.bySemanticsLabel(
          shoppingList.checkItem(name: 'Joghurt'),
        );

        await tester.tap(checkYoghurt);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.idle();
        await tester.tap(checkYoghurt);
        await completeWriteWithoutTime(tester);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(inOpenGroup('Joghurt'), findsOneWidget);
        expect(inCheckedSection('Joghurt'), findsNothing);
        final database = container.read(appDatabaseProvider);
        final commands = await tester.runAsync(
          () => database.select(database.syncCommands).get(),
        );
        expect([
          for (final command in commands!) command.kind,
        ], everyElement('create'));
        semantics.dispose();
      },
    );

    testWidgets(
      'a tap while a held item is still being opened is ignored, so it stays open without a command for the server',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
          isCheckedSectionExpanded: true,
        );

        await check(tester, 'Joghurt');
        final uncheckYoghurt = find.bySemanticsLabel(
          shoppingList.uncheckItem(name: 'Joghurt'),
        );
        await tester.tap(uncheckYoghurt);
        await tester.tap(uncheckYoghurt);
        await completeWriteWithoutTime(tester);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(inOpenGroup('Joghurt'), findsOneWidget);
        expect(inCheckedSection('Joghurt'), findsNothing);
        final database = container.read(appDatabaseProvider);
        final commands = await tester.runAsync(
          () => database.select(database.syncCommands).get(),
        );
        expect([
          for (final command in commands!) command.kind,
        ], everyElement('create'));
        semantics.dispose();
      },
    );

    testWidgets(
      'opening one of several held items restarts the time of the others, and no command is left for the opened item',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot', 'Eier'],
          checkedNames: [],
          isCheckedSectionExpanded: true,
        );
        final listId = container.read(openedShoppingListProvider).listId!;
        final items = await tester.runAsync(
          () => container.read(shoppingItemsProvider(listId).future),
        );
        final yoghurtId = items!
            .singleWhere((item) => item.name == 'Joghurt')
            .id;

        await check(tester, 'Joghurt');
        await check(tester, 'Brot');
        await check(tester, 'Eier');
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Joghurt')),
        );
        await completeWriteWithoutTime(tester);
        await tester.pump(const Duration(milliseconds: 800));
        await pumpBounded(tester);

        expect(inOpenGroup('Brot'), findsOneWidget);
        expect(inOpenGroup('Eier'), findsOneWidget);
        expect(inCheckedSection('Brot'), findsNothing);

        await tester.pump(const Duration(seconds: 1));
        await pumpBounded(tester);

        expect(inCheckedSection('Brot'), findsOneWidget);
        expect(inCheckedSection('Eier'), findsOneWidget);
        expect(inOpenGroup('Joghurt'), findsOneWidget);
        final database = container.read(appDatabaseProvider);
        final commands = await tester.runAsync(
          () => database.select(database.syncCommands).get(),
        );
        expect(
          [
            for (final command in commands!)
              if (command.recordId == yoghurtId) command.kind,
          ],
          ['create'],
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'items checked one second apart move into the checked section together',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot', 'Eier'],
          checkedNames: [],
          isCheckedSectionExpanded: true,
        );

        await check(tester, 'Joghurt');
        await tester.pump(const Duration(seconds: 1));
        await check(tester, 'Brot');
        await tester.pump(const Duration(seconds: 1));

        expect(inOpenGroup('Joghurt'), findsOneWidget);
        expect(inOpenGroup('Brot'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(inCheckedSection('Joghurt'), findsOneWidget);
        expect(inCheckedSection('Brot'), findsOneWidget);
        expect(inOpenGroup('Eier'), findsOneWidget);
        semantics.dispose();
      },
    );

    testWidgets(
      'every added item shows the next example in the entry field, cycling through all without repeating one in a row',
      (tester) async {
        final container = await openShoppingListTab(tester);
        await createShoppingList(tester, container, 'Wocheneinkauf');
        final shown = [shownExample()];

        for (var added = 0; added < examples.length; added++) {
          await tester.enterText(
            find.byType(TextField).first,
            'Artikel $added',
          );
          await tester.testTextInput.receiveAction(TextInputAction.send);
          await settleShoppingWrite(tester);
          shown.add(shownExample());
        }

        expect(shown.skip(1), [
          for (final example in shown.take(examples.length))
            nextExample(example),
        ]);
        expect(shown.last, shown.first);
      },
    );

    testWidgets(
      'opening another list shows the next example in the entry field',
      (tester) async {
        final container = await openShoppingListTab(tester);
        await createShoppingList(tester, container, 'Wocheneinkauf');
        final otherListId = await createShoppingList(
          tester,
          container,
          'Party',
        );
        final shownBefore = shownExample();

        container.read(openedShoppingListProvider.notifier).open(otherListId);
        await tester.pumpAndSettle();

        expect(shownExample(), nextExample(shownBefore));
      },
    );

    testWidgets(
      'checking the last open item plays a medium impact once, checking another item does not',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );
        final haptics = recordHaptics(tester);

        await check(tester, 'Joghurt');
        await waitForCheckedItemsToMove(tester);

        expect(haptics, ['HapticFeedbackType.selectionClick']);

        await check(tester, 'Brot');
        await waitForCheckedItemsToMove(tester);

        expect(haptics, [
          'HapticFeedbackType.selectionClick',
          'HapticFeedbackType.selectionClick',
          'HapticFeedbackType.mediumImpact',
        ]);
        semantics.dispose();
      },
    );

    testWidgets(
      'removing the checked items from the all done notice removes them and offers to undo',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: [],
          checkedNames: ['Eier', 'Saft'],
        );

        await tester.tap(find.text(shoppingList.allChecked.removeChecked));
        await settleShoppingWrite(tester);

        expect(await storedNames(tester, container), isEmpty);
        expect(find.text(deletion.removed(n: 2)), findsOneWidget);
      },
    );
  });
}
