import 'package:app/app/core/accessibility/accessibility_action_timeout_provider.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/deletion_undo_queue_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/longer_deletion_undo_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/views/feedback/shopping_write_message.dart';
import 'package:app/app/features/shopping_list/widgets/feedback/show_shopping_write_result.dart';
import 'package:app/app/ui_kit/components/notices/countdown_bar.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/reduced_motion.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final shoppingList = AppLocale.de.buildSync().shoppingList;
  final deletion = shoppingList.deletion;

  Future<void> removeCheckedFromMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(shoppingList.menu.deleteChecked));
    await settleShoppingWrite(tester);
  }

  Future<void> waitFor(WidgetTester tester, Duration duration) async {
    await tester.pump(duration);
    await pumpBounded(tester);
  }

  bool isMessageFullyShown(WidgetTester tester) =>
      tester.widget<SnackBar>(find.byType(SnackBar)).animation!.isCompleted;

  /// The timer of the message starts with the frame that ends its entrance.
  Future<void> pumpUntilTheMessageHasEntered(WidgetTester tester) async {
    for (var frame = 0; frame < 60 && !isMessageFullyShown(tester); frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  final countdownBar = find.byType(CountdownBar);

  double countdownWidth(WidgetTester tester) => tester
      .getSize(
        find.descendant(of: countdownBar, matching: find.byType(DecoratedBox)),
      )
      .width;

  void simulateAccessibilityFeatures(
    WidgetTester tester,
    FakeAccessibilityFeatures features,
  ) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = features;
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  group('deletion undo', () {
    testWidgets('clearing a single checked item names it in the message', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: ['Eier'],
      );

      await removeCheckedFromMenu(tester);

      expect(find.text(deletion.removedSingle(name: 'Eier')), findsOneWidget);
    });

    testWidgets(
      'removing checked items names and queues only the items still checked when the write runs',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: [],
          checkedNames: ['Eier', 'Milch'],
        );
        final database = container.read(appDatabaseProvider);
        await tester.runAsync(() async {
          final milk = await (database.select(
            database.shoppingListItems,
          )..where((item) => item.name.equals('Milch'))).getSingle();
          await container
              .read(shoppingItemRepositoryProvider)
              .setChecked(milk.id, checked: false);
        });

        await tester.tap(find.text(shoppingList.allChecked.removeChecked));
        await settleShoppingWrite(tester);

        expect(find.text(deletion.removedSingle(name: 'Eier')), findsOneWidget);
        expect(
          [
            for (final item
                in container.read(deletionUndoQueueProvider).itemsBefore)
              item.name,
          ],
          ['Eier'],
        );
      },
    );

    testWidgets('a long item name stays on one line in the message', (
      tester,
    ) async {
      final longName = List.filled(8, 'Sehr langer Artikelname').join(' ');
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [longName],
      );

      await removeCheckedFromMenu(tester);

      final message = find.text(deletion.removedSingle(name: longName));
      final paragraph = tester.renderObject<RenderParagraph>(message);
      final oneLine = TextPainter(
        text: TextSpan(text: longName, style: paragraph.text.style),
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
      )..layout();
      addTearDown(oneLine.dispose);
      expect(tester.getSize(message).height, oneLine.height);
    });

    testWidgets(
      'undoing a deletion within the message brings the item back under its id and leaves no command for the server',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: [],
        );
        final database = container.read(appDatabaseProvider);
        Future<List<String>> readItemIds() async => [
          for (final item in (await tester.runAsync(
            () => database.select(database.shoppingListItems).get(),
          ))!)
            item.id,
        ];
        final itemIdsBefore = await readItemIds();

        await swipeAwayShoppingItem(tester, 'Joghurt');
        await undoShoppingDeletion(tester);

        expect(await readItemIds(), itemIdsBefore);
        expect(
          await readSyncCommandKinds(tester, database),
          everyElement('create'),
        );
      },
    );

    testWidgets(
      'opening another list closes the message and forgets the deletion',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );
        final otherListId = await createShoppingList(
          tester,
          container,
          'Drogerie',
        );

        await swipeAwayShoppingItem(tester, 'Joghurt');
        container.read(openedShoppingListProvider.notifier).open(otherListId);
        await pumpBounded(tester);

        expect(find.text(deletion.undo), findsNothing);
        expect(container.read(deletionUndoQueueProvider).itemsBefore, isEmpty);
      },
    );

    testWidgets(
      'a write message that replaced the undo message stays when another list opens',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );
        final otherListId = await createShoppingList(
          tester,
          container,
          'Drogerie',
        );
        final translations = AppLocale.de.buildSync();
        const limitExceeded = ShoppingWriteResult.limitExceeded(
          ShoppingListLimit.itemsPerList,
        );

        await swipeAwayShoppingItem(tester, 'Joghurt');
        final (context, _) = shoppingListScreenContext(tester);
        showShoppingWriteResult(
          ScaffoldMessenger.of(context),
          translations,
          limitExceeded,
        );
        await pumpBounded(tester);
        container.read(openedShoppingListProvider.notifier).open(otherListId);
        await pumpBounded(tester);

        expect(
          find.text(shoppingWriteMessage(translations, limitExceeded)!),
          findsOneWidget,
        );
      },
    );

    testWidgets('the message closes after four seconds by default', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );

      await swipeAwayShoppingItem(tester, 'Joghurt', advanceTime: false);
      await pumpUntilTheMessageHasEntered(tester);
      await tester.pump(
        deletionUndoDuration - const Duration(milliseconds: 100),
      );

      expect(isMessageFullyShown(tester), isTrue);

      await waitFor(tester, const Duration(milliseconds: 200));

      expect(find.text(deletion.undo), findsNothing);
    });

    testWidgets(
      'with the longer undo time the message stays ten seconds instead of four',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );
        await tester.runAsync(
          () => container
              .read(longerDeletionUndoProvider.notifier)
              .select(enabled: true),
        );

        await swipeAwayShoppingItem(tester, 'Joghurt', advanceTime: false);

        expect(
          tester.widget<CountdownBar>(countdownBar).duration,
          longerDeletionUndoDuration,
        );

        await pumpUntilTheMessageHasEntered(tester);
        await tester.pump(
          longerDeletionUndoDuration - const Duration(milliseconds: 100),
        );

        expect(isMessageFullyShown(tester), isTrue);

        await waitFor(tester, const Duration(milliseconds: 200));

        expect(find.text(deletion.undo), findsNothing);
      },
    );

    testWidgets(
      'with assistive technology and no system action timeout the message closes after ten seconds with a countdown bar',
      (tester) async {
        simulateAccessibilityFeatures(
          tester,
          const FakeAccessibilityFeatures(accessibleNavigation: true),
        );
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );

        await swipeAwayShoppingItem(tester, 'Joghurt', advanceTime: false);

        expect(
          tester.widget<CountdownBar>(countdownBar).duration,
          longerDeletionUndoDuration,
        );

        await pumpUntilTheMessageHasEntered(tester);
        await tester.pump(
          longerDeletionUndoDuration - const Duration(milliseconds: 100),
        );

        expect(isMessageFullyShown(tester), isTrue);

        await waitFor(tester, const Duration(milliseconds: 200));

        expect(find.text(deletion.undo), findsNothing);
      },
    );

    testWidgets('a longer system action timeout keeps the message that long', (
      tester,
    ) async {
      const actionTimeout = Duration(seconds: 20);
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );
      container.read(accessibilityActionTimeoutProvider.notifier).state =
          actionTimeout;

      await swipeAwayShoppingItem(tester, 'Joghurt', advanceTime: false);

      expect(tester.widget<CountdownBar>(countdownBar).duration, actionTimeout);

      await pumpUntilTheMessageHasEntered(tester);
      await tester.pump(actionTimeout - const Duration(milliseconds: 100));

      expect(isMessageFullyShown(tester), isTrue);

      await waitFor(tester, const Duration(milliseconds: 200));

      expect(find.text(deletion.undo), findsNothing);
    });

    testWidgets(
      'a system action timeout shorter than the undo time keeps the undo time',
      (tester) async {
        final container = await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );
        container.read(accessibilityActionTimeoutProvider.notifier).state =
            const Duration(seconds: 2);

        await swipeAwayShoppingItem(tester, 'Joghurt', advanceTime: false);
        await pumpUntilTheMessageHasEntered(tester);
        await tester.pump(
          deletionUndoDuration - const Duration(milliseconds: 100),
        );

        expect(isMessageFullyShown(tester), isTrue);

        await waitFor(tester, const Duration(milliseconds: 200));

        expect(find.text(deletion.undo), findsNothing);
      },
    );

    testWidgets(
      'the countdown bar runs for the undo time, shrinks and closes with the message',
      (tester) async {
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot'],
          checkedNames: [],
        );

        await swipeAwayShoppingItem(tester, 'Joghurt');

        expect(
          tester.widget<CountdownBar>(countdownBar).duration,
          const Duration(seconds: 4),
        );
        final widthAfterDeletion = countdownWidth(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(countdownWidth(tester), lessThan(widthAfterDeletion));

        await waitFor(tester, const Duration(seconds: 4));

        expect(countdownBar, findsNothing);
        expect(find.text(deletion.undo), findsNothing);
      },
    );

    testWidgets(
      'deletions in quick succession replace the message with one counting all of them from the start',
      (tester) async {
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt', 'Brot', 'Eier'],
          checkedNames: [],
        );

        await swipeAwayShoppingItem(tester, 'Joghurt');
        await tester.drag(find.text('Brot'), const Offset(-400, 0));
        await tester.pump(const Duration(milliseconds: 300));
        await swipeAwayShoppingItem(tester, 'Eier');

        expect(find.text(deletion.multiple(count: 3)), findsOneWidget);

        await waitFor(tester, const Duration(seconds: 2));

        expect(find.text(deletion.multiple(count: 3)), findsOneWidget);

        await waitFor(tester, const Duration(seconds: 3));

        expect(find.text(deletion.undo), findsNothing);
      },
    );

    testWidgets('with animations disabled the message shows no countdown bar', (
      tester,
    ) async {
      disableAnimations(tester);
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );

      await swipeAwayShoppingItem(tester, 'Joghurt');

      expect(find.text(deletion.single(name: 'Joghurt')), findsOneWidget);
      expect(
        find.descendant(of: countdownBar, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
    });
  });
}
