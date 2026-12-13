import 'package:app/app/features/shopping_list/providers/items/longer_deletion_undo_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final shoppingList = AppLocale.de.buildSync().shoppingList;
  final deletion = shoppingList.deletion;

  Future<void> swipeAway(WidgetTester tester, String name) async {
    await tester.drag(find.text(name), const Offset(-400, 0));
    await settleShoppingWrite(tester);
  }

  Future<void> removeCheckedFromMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(shoppingList.menu.deleteChecked));
    await settleShoppingWrite(tester);
  }

  Future<void> waitFor(WidgetTester tester, Duration duration) async {
    await tester.pump(duration);
    await tester.pumpAndSettle();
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

    testWidgets('a long item name stays on one line in the message', (
      tester,
    ) async {
      final longName = List.filled(4, 'Sehr langer Artikelname').join(' ');
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [longName],
      );

      await removeCheckedFromMenu(tester);

      final message = tester.widget<Text>(
        find.text(deletion.removedSingle(name: longName)),
      );
      expect((message.maxLines, message.overflow), (1, TextOverflow.ellipsis));
    });

    testWidgets('the message closes after four seconds by default', (
      tester,
    ) async {
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );

      await swipeAway(tester, 'Joghurt');
      await waitFor(tester, const Duration(seconds: 4));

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

        await swipeAway(tester, 'Joghurt');
        await waitFor(tester, const Duration(seconds: 5));

        expect(find.text(deletion.undo), findsOneWidget);

        await waitFor(tester, const Duration(seconds: 5));

        expect(find.text(deletion.undo), findsNothing);
      },
    );

    testWidgets('with a screen reader the message stays until it is replaced', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot', 'Eier'],
        checkedNames: [],
      );

      await swipeAway(tester, 'Joghurt');
      await waitFor(tester, const Duration(minutes: 1));

      expect(find.text(deletion.single(name: 'Joghurt')), findsOneWidget);

      await swipeAway(tester, 'Brot');

      expect(find.text(deletion.multiple(count: 2)), findsOneWidget);
      expect(find.text(deletion.single(name: 'Joghurt')), findsNothing);
    });
  });
}
