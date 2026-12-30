import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/status/sync_activity_provider.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/features/credits/credits_page.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_view.dart';
import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../helpers/authentication.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../../credits/credits_test_setup.dart';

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

  group('the credits at the end of the line', () {
    late Answer answerCredits;
    late int creditRequestCount;

    setUp(() {
      creditRequestCount = 0;
      answerCredits = (_) async => jsonResponse(creditsBody(balance: 12));
    });

    Future<ProviderContainer> openList(WidgetTester tester) async {
      final container = await openShoppingListTab(
        tester,
        respondFromApi: (request) {
          if (request.uri.path != '/v1/credits') {
            return respondAsApi(request);
          }
          creditRequestCount++;
          return answerCredits(request);
        },
      );
      await createShoppingList(tester, container, 'Party');
      return container;
    }

    testWidgets('a tap on the balance opens the credits page and one next to '
        'it the sheet about the sync', (tester) async {
      await openList(tester);

      await tester.tap(find.text('12'));
      await tester.pumpAndSettle();
      expect(find.byType(CreditsPage), findsOneWidget);
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();
      expect(find.byType(CreditsPage), findsNothing);

      await tester.tap(find.byType(SyncStatusLine));
      await tester.pumpAndSettle();
      expect(find.byType(SyncStatusView), findsOneWidget);
      expect(find.byType(CreditsPage), findsNothing);
    });

    testWidgets('without credits the bolt alone opens the page, and no dialog '
        'reports the failed request', (tester) async {
      answerCredits = withoutNetwork;
      await openList(tester);
      expect(find.byType(MessageDialog), findsNothing);

      await tester.tap(find.byIcon(Symbols.bolt_rounded));
      await tester.pumpAndSettle();

      expect(find.byType(CreditsPage), findsOneWidget);
    });

    testWidgets('screen readers find the sync and the credits as two buttons, '
        'also when the credits may be outdated', (tester) async {
      final handle = tester.ensureSemantics();
      final container = await openList(tester);
      final outdated = RegExp('kann veraltet sein');
      expect(find.semantics.byLabel('12 Credits'), findsOneWidget);
      expect(find.semantics.byLabel('Alles abgeglichen'), findsOneWidget);
      expect(find.semantics.byLabel(outdated), findsNothing);

      answerCredits = unavailable;
      container.read(networkAvailableProvider.notifier).state = false;
      await tester.pumpAndSettle();
      container.read(networkAvailableProvider.notifier).state = true;
      await tester.pumpAndSettle();

      expect(find.text('12'), findsOneWidget);
      expect(find.semantics.byLabel(outdated), findsOneWidget);
      handle.dispose();
    });

    testWidgets('coming back to the tab fetches the credits, closing a sheet '
        'does not', (tester) async {
      await openList(tester);
      final openedCount = creditRequestCount;

      await tester.tap(find.byType(SyncStatusLine));
      await tester.pumpAndSettle();
      expect(find.byType(SyncStatusView), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(SyncStatusView), findsNothing);
      expect(creditRequestCount, openedCount);

      final tabs = AppLocale.de.buildSync().home.tabs;
      await tester.tap(find.text(tabs.chat.label));
      await tester.pumpAndSettle();
      expect(creditRequestCount, openedCount);

      answerCredits = (_) async => jsonResponse(creditsBody(balance: 5));
      await tester.tap(find.text(tabs.shoppingList.label));
      await tester.pumpAndSettle();
      expect(creditRequestCount, openedCount + 1);
      expect(find.text('5'), findsOneWidget);
    });
  });
}
