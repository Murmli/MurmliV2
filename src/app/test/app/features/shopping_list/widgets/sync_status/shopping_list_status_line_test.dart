import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/status/sync_activity_provider.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  const settlingTime = Duration(seconds: 2);
  const counter = '1 von 3 erledigt';

  Future<void> sendWaitingChanges(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(() => database.delete(database.syncCommands).go());
    await settleShoppingWrite(tester, advanceTime: false);
  }

  Future<ProviderContainer> openSyncedList(WidgetTester tester) async {
    final container = await openShoppingListTabWithItems(
      tester,
      openNames: ['Joghurt', 'Brot'],
      checkedNames: ['Eier'],
    );
    await sendWaitingChanges(tester, container);
    expect(find.text(counter), findsOneWidget);
    return container;
  }

  Future<void> renameList(
    WidgetTester tester,
    ProviderContainer container,
    String name,
  ) async {
    final listId = container.read(openedShoppingListProvider).listId!;
    await tester.runAsync(
      () => container
          .read(shoppingListRepositoryProvider)
          .renameList(listId, name),
    );
    await settleShoppingWrite(tester, advanceTime: false);
  }

  testWidgets('a change shows as waiting only when it is not sent within 2 '
      'seconds, and its sending shows at once', (tester) async {
    final container = await openSyncedList(tester);

    await renameList(tester, container, 'Party');
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.text(counter), findsOneWidget);
    await sendWaitingChanges(tester, container);
    await tester.pump(settlingTime);
    expect(find.text(counter), findsOneWidget);

    await renameList(tester, container, 'Baumarkt');
    await tester.pump(settlingTime);
    expect(find.text('1 wartet · $counter'), findsOneWidget);

    await sendWaitingChanges(tester, container);
    expect(find.text(counter), findsOneWidget);
  });

  testWidgets('it shows a missing network at once and a failing sync until a '
      'round has completed', (tester) async {
    final container = await openSyncedList(tester);
    final network = container.read(networkAvailableProvider.notifier);
    final activity = container.read(currentSyncActivityProvider.notifier);

    network.state = false;
    await tester.pump();
    expect(find.text('Offline · $counter'), findsOneWidget);

    network.state = true;
    activity.state = SyncActivity.backingOff;
    await tester.pump();
    expect(find.text('Nicht abgeglichen · $counter'), findsOneWidget);

    activity.state = SyncActivity.syncing;
    await tester.pump(settlingTime);
    expect(find.text('Nicht abgeglichen · $counter'), findsOneWidget);

    activity.state = SyncActivity.idle;
    await tester.pumpAndSettle();
    expect(find.text(counter), findsOneWidget);
  });

  testWidgets('a failing sync shows without a pause after opening another list '
      'whose items still load during a retry', (tester) async {
    const loadingTime = Duration(milliseconds: 20);
    final container = await openShoppingListTab(
      tester,
      overrides: [
        shoppingItemsProvider.overrideWith(
          (ref, listId) =>
              Stream.fromFuture(Future.delayed(loadingTime, () => const [])),
        ),
      ],
    );
    await createShoppingList(tester, container, 'Party');
    final otherListId = await createShoppingList(tester, container, 'Baumarkt');
    await tester.pumpAndSettle(loadingTime);
    final activity = container.read(currentSyncActivityProvider.notifier)
      ..state = SyncActivity.backingOff;
    await tester.pump();
    await tester.pump(settlingTime);
    expect(find.text('Nicht abgeglichen'), findsOneWidget);
    activity.state = SyncActivity.syncing;

    container.read(openedShoppingListProvider.notifier).open(otherListId);
    await tester.pump();
    expect(find.byType(SyncStatusLine), findsNothing);
    await tester.pump(loadingTime);
    await tester.pump();

    expect(find.text('Nicht abgeglichen'), findsOneWidget);
  });

  testWidgets('a tap opens the sheet with the status the line shows', (
    tester,
  ) async {
    final container = await openSyncedList(tester);
    await renameList(tester, container, 'Party');
    await tester.pump(settlingTime);

    await tester.tap(find.byType(SyncStatusLine));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SyncStatusView), findsOneWidget);
    expect(find.text('Änderungen warten'), findsOneWidget);
  });
}
