import 'dart:async';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/status/sync_activity_provider.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_view.dart';
import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

/// The real one runs rounds against the server and keeps timers.
class _ManualSyncScheduler extends Fake implements SyncScheduler {
  final rounds = <Completer<void>>[];

  @override
  Future<void> syncNow() {
    final round = Completer<void>();
    rounds.add(round);
    return round.future;
  }
}

void main() {
  const settlingTime = Duration(seconds: 2);
  final now = DateTime(2026, 12, 24, 18);
  final sheet = find.byType(SyncStatusView);
  final syncButton = find.widgetWithText(FilledButton, 'Jetzt abgleichen');
  late _ManualSyncScheduler scheduler;

  setUp(() => scheduler = _ManualSyncScheduler());

  Finder valueOf(String title, String value) => find.descendant(
    of: find.widgetWithText(ListTile, title),
    matching: find.text(value),
  );

  Future<void> completeRound(
    WidgetTester tester,
    ProviderContainer container, {
    required DateTime at,
  }) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(
      () => database.transaction(() async {
        await database.delete(database.syncCommands).go();
        await database
            .update(database.syncStates)
            .write(
              SyncStatesCompanion(
                lastSyncedAt: Value(at.millisecondsSinceEpoch),
              ),
            );
      }),
    );
    await tester.pumpAndSettle();
  }

  Future<ProviderContainer> openList(
    WidgetTester tester, {
    bool networkAvailable = true,
  }) async {
    final container = await openShoppingListTab(
      tester,
      networkAvailable: networkAvailable,
      clock: Clock.fixed(now),
      overrides: [syncSchedulerProvider.overrideWithValue(scheduler)],
    );
    await createShoppingList(tester, container, 'Wocheneinkauf');
    return container;
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byType(SyncStatusLine));
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
  }

  testWidgets('it names status, waiting changes and last sync and follows them '
      'while it is open', (tester) async {
    final container = await openList(tester);
    await tester.pump(settlingTime);

    await openSheet(tester);
    expect(find.text('Änderungen warten'), findsOneWidget);
    expect(valueOf('Wartende Änderungen', '1'), findsOneWidget);
    expect(valueOf('Zuletzt abgeglichen', 'Noch nicht'), findsOneWidget);

    await completeRound(
      tester,
      container,
      at: now.subtract(const Duration(minutes: 1)),
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Alles abgeglichen')),
      findsOneWidget,
    );
    expect(valueOf('Wartende Änderungen', 'Keine'), findsOneWidget);
    expect(valueOf('Zuletzt abgeglichen', 'heute, 17:59'), findsOneWidget);

    container.read(currentSyncActivityProvider.notifier).state =
        SyncActivity.backingOff;
    await tester.pump();
    await tester.pump(settlingTime);
    expect(
      find.descendant(of: sheet, matching: find.text('Nicht abgeglichen')),
      findsOneWidget,
    );
  });

  testWidgets('it names no number while a waiting change does not show yet', (
    tester,
  ) async {
    final container = await openList(tester);
    await completeRound(tester, container, at: now);
    await createShoppingList(tester, container, 'Party');

    await tester.tap(find.byType(SyncStatusLine));
    await tester.pump(const Duration(milliseconds: 500));
    expect(valueOf('Wartende Änderungen', 'Keine'), findsOneWidget);

    await tester.pump(settlingTime);
    expect(valueOf('Wartende Änderungen', '1'), findsOneWidget);
  });

  testWidgets('it counts a change whose hold ended without a network', (
    tester,
  ) async {
    final container = await openShoppingListTabWithItems(
      tester,
      openNames: ['Joghurt', 'Brot'],
      checkedNames: [],
      clock: clock,
    );
    await completeRound(tester, container, at: now);
    container.read(networkAvailableProvider.notifier).state = false;
    await tester.tap(find.bySemanticsLabel('Joghurt abhaken'));
    await settleShoppingWrite(tester, advanceTime: false);
    await tester.pump(checkCommandHold);
    await tester.pumpAndSettle();

    await openSheet(tester);

    expect(valueOf('Wartende Änderungen', '1'), findsOneWidget);
  });

  testWidgets('its button runs one sync at a time and shows it until it has '
      'ended', (tester) async {
    await openList(tester);
    await openSheet(tester);

    await tester.tap(syncButton);
    await tester.pump();
    expect(syncButton, findsNothing);
    await tester.tap(find.byType(FilledButton));
    expect(scheduler.rounds, hasLength(1));

    scheduler.rounds.single.complete();
    await tester.pumpAndSettle();
    await tester.tap(syncButton);
    expect(scheduler.rounds, hasLength(2));
  });

  testWidgets('a sync that ends after the sheet was closed changes nothing', (
    tester,
  ) async {
    await openList(tester);
    await openSheet(tester);
    await tester.tap(syncButton);
    await tester.pump();

    await tester.tapAt(const Offset(200, 10));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(sheet, findsNothing);
    scheduler.rounds.single.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await openSheet(tester);
    expect(syncButton, findsOneWidget);
  });

  testWidgets('it stays open when the opened list vanishes', (tester) async {
    final openedListName = find.descendant(
      of: find.byType(HomeHeader),
      matching: find.text('Wocheneinkauf'),
    );
    final container = await openList(tester);
    await openSheet(tester);
    expect(openedListName, findsOneWidget);

    final database = container.read(appDatabaseProvider);
    await tester.runAsync(() => database.delete(database.shoppingLists).go());
    await tester.pumpAndSettle();

    expect(openedListName, findsNothing);
    expect(sheet, findsOneWidget);
  });

  testWidgets('without a network its button still starts a sync', (
    tester,
  ) async {
    await openList(tester, networkAvailable: false);
    await openSheet(tester);
    expect(
      find.text(
        'Alles ist auf diesem Gerät gespeichert und wird später gesendet.',
      ),
      findsOneWidget,
    );

    await tester.tap(syncButton);

    expect(scheduler.rounds, hasLength(1));
  });

  testWidgets('its button is blocked with an explanation from the moment the '
      'server asks to wait until a round has completed', (tester) async {
    final explanation = find.text(
      'Der Server braucht gerade eine Pause, danach geht der Abgleich automatisch weiter. Deine Änderungen sind auf diesem Gerät gespeichert.',
    );
    final container = await openList(tester);
    await completeRound(tester, container, at: now);
    await openSheet(tester);
    expect(
      find.descendant(of: sheet, matching: find.text('Alles abgeglichen')),
      findsOneWidget,
    );
    final activity = container.read(currentSyncActivityProvider.notifier)
      ..state = SyncActivity.waitingForServer;
    await tester.pump();
    expect(explanation, findsOneWidget);
    await tester.tap(syncButton);
    expect(scheduler.rounds, isEmpty);

    activity.state = SyncActivity.syncing;
    await tester.pump();
    expect(explanation, findsOneWidget);
    await tester.tap(syncButton);
    expect(scheduler.rounds, isEmpty);

    activity.state = SyncActivity.idle;
    await tester.pumpAndSettle();
    expect(explanation, findsNothing);
    await tester.tap(syncButton);
    expect(scheduler.rounds, hasLength(1));
  });

  testWidgets('without a network its button is blocked, too, while the server '
      'asked to wait', (tester) async {
    final container = await openList(tester, networkAvailable: false);
    container.read(currentSyncActivityProvider.notifier).state =
        SyncActivity.waitingForServer;
    await openSheet(tester);
    expect(
      find.descendant(of: sheet, matching: find.text('Offline')),
      findsOneWidget,
    );

    await tester.tap(syncButton);

    expect(scheduler.rounds, isEmpty);
  });
}
