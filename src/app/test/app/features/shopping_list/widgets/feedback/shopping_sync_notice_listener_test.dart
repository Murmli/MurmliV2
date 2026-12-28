import 'dart:async';

import 'package:app/app/core/accessibility/accessibility_action_timeout_provider.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/core/sync/sync_notice.dart';
import 'package:app/app/features/settings/settings_page.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/lifecycle.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

typedef _Notice = ({
  SyncNoticeKind kind,
  String scopeId,
  String? label,
  String? reason,
});

void main() {
  final shoppingList = AppLocale.de.buildSync().shoppingList;
  final lists = shoppingList.lists;
  final unappliedChanges = shoppingList.unappliedChanges;

  _Notice removedList(String? name) => (
    kind: SyncNoticeKind.removedScope,
    scopeId: 'removed-$name',
    label: name,
    reason: null,
  );

  _Notice rejection(String reason) => (
    kind: SyncNoticeKind.rejectedCommand,
    scopeId: 'list',
    label: null,
    reason: reason,
  );

  const parkedCommand = (
    kind: SyncNoticeKind.parkedCommand,
    scopeId: 'list',
    label: null,
    reason: null,
  );

  Future<void> receive(
    WidgetTester tester,
    ProviderContainer container,
    List<_Notice> notices,
  ) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(
      () => database.transaction(() async {
        for (final notice in notices) {
          await insertSyncNotice(
            database,
            notice.kind,
            scopeId: notice.scopeId,
            label: notice.label,
            reason: notice.reason,
          );
        }
      }),
    );
    await settleShoppingWrite(tester);
  }

  Future<List<int>> storedNoticeIds(
    WidgetTester tester,
    ProviderContainer container,
  ) => readSyncNoticeIds(tester, container.read(appDatabaseProvider));

  /// Lets the visible message run out, so a queued one would follow.
  Future<void> letMessageExpire(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await settleShoppingWrite(tester);
  }

  Future<void> changeLifecycleStates(
    WidgetTester tester,
    List<AppLifecycleState> states,
  ) async {
    for (final state in states) {
      await changeLifecycleState(tester, state);
    }
  }

  Future<ProviderContainer> openEditorOfJoghurt(WidgetTester tester) async {
    final container = await openShoppingListTabWithItems(
      tester,
      openNames: ['Joghurt'],
      checkedNames: [],
    );
    await openShoppingItemEditorFromList(tester, 'Joghurt');
    expect(find.text(shoppingList.editor.title), findsOneWidget);
    return container;
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(5, 5));
    await settleShoppingWrite(tester);
  }

  group('sync notices', () {
    testWidgets('a removed list that was not opened is named once and stays '
        'settled after a restart', (tester) async {
      final container = await openShoppingListTab(tester);
      await createShoppingList(tester, container, 'Alpha');

      await receive(tester, container, [removedList('Beta')]);

      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
      expect(await storedNoticeIds(tester, container), isEmpty);

      await letMessageExpire(tester);

      expect(find.byType(SnackBar), findsNothing);

      await openShoppingListTab(
        tester,
        firstSyncCompleted: false,
        database: container.read(appDatabaseProvider),
      );
      await settleShoppingWrite(tester);

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a notice stored before the app started is shown', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      final database = container.read(appDatabaseProvider);
      await tester.pumpWidget(const SizedBox());
      await receive(tester, container, [removedList('Beta')]);

      await openShoppingListTab(
        tester,
        firstSyncCompleted: false,
        database: database,
      );
      await settleShoppingWrite(tester);

      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
    });

    testWidgets('several removed lists share one message, an unnamed one '
        'under the default name', (tester) async {
      final container = await openShoppingListTab(tester);

      await receive(tester, container, [
        removedList('Beta'),
        removedList(null),
      ]);

      expect(
        find.text(
          lists.severalUnavailable(names: 'Beta, ${shoppingList.defaultName}'),
        ),
        findsOneWidget,
      );

      await letMessageExpire(tester);

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('several rejected and parked changes share one message', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);

      await receive(tester, container, [
        rejection('invalid'),
        rejection('tooOld'),
        parkedCommand,
      ]);

      expect(find.text(unappliedChanges.general), findsOneWidget);
      expect(await storedNoticeIds(tester, container), isEmpty);

      await letMessageExpire(tester);

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a clock that is ahead is named and explained behind the '
        'action', (tester) async {
      final container = await openShoppingListTab(tester);

      await receive(tester, container, [
        rejection('invalid'),
        rejection('clockAhead'),
      ]);

      expect(find.text(unappliedChanges.clockAhead), findsOneWidget);
      expect(find.text(unappliedChanges.general), findsNothing);

      await tester.tap(find.text(unappliedChanges.more));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(MessageDialog),
          matching: find.text(unappliedChanges.clockDialog.message),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the clock message closes by itself, but not before the '
        'action timeout of the system', (tester) async {
      final container = await openShoppingListTab(tester);
      container.read(accessibilityActionTimeoutProvider.notifier).state =
          const Duration(seconds: 30);
      await receive(tester, container, [rejection('clockAhead')]);

      await tester.pump(const Duration(seconds: 20));
      await tester.pumpAndSettle();

      expect(find.text(unappliedChanges.clockAhead), findsOneWidget);

      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();

      expect(find.text(unappliedChanges.clockAhead), findsNothing);
    });

    testWidgets('removed lists and rejected changes follow each other as two '
        'messages', (tester) async {
      final container = await openShoppingListTab(tester);

      await receive(tester, container, [
        rejection('invalid'),
        removedList('Beta'),
      ]);

      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
      expect(await storedNoticeIds(tester, container), hasLength(1));

      await letMessageExpire(tester);

      expect(find.text(unappliedChanges.general), findsOneWidget);
      expect(await storedNoticeIds(tester, container), isEmpty);
    });

    testWidgets('a notice arriving in the background is shown after returning '
        'to the foreground', (tester) async {
      final container = await openShoppingListTab(tester);
      await changeLifecycleStates(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);

      await receive(tester, container, [removedList('Beta')]);

      expect(find.byType(SnackBar), findsNothing);
      expect(await storedNoticeIds(tester, container), hasLength(1));

      await changeLifecycleStates(tester, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await settleShoppingWrite(tester);

      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
    });

    testWidgets('a notice is shown while the settings cover the tabs', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      unawaited(container.read(appRouterProvider).push(const SettingsRoute()));
      await tester.pumpAndSettle();

      await receive(tester, container, [removedList('Beta')]);

      expect(
        find.descendant(
          of: find.byType(SettingsPage),
          matching: find.text(lists.unavailable(name: 'Beta')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a notice waits until the undo of a deletion has run out', (
      tester,
    ) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );
      await swipeAwayShoppingItem(tester, 'Joghurt', advanceTime: false);
      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => insertSyncNotice(
          database,
          SyncNoticeKind.removedScope,
          scopeId: 'removed',
          label: 'Beta',
        ),
      );
      await settleShoppingWrite(tester, advanceTime: false);

      expect(find.text(shoppingList.deletion.undo), findsOneWidget);
      expect(find.text(lists.unavailable(name: 'Beta')), findsNothing);
      expect(await storedNoticeIds(tester, container), hasLength(1));

      await pumpBounded(tester);
      await tester.pump(deletionUndoDuration);
      await settleShoppingWrite(tester);

      expect(find.text(shoppingList.deletion.undo), findsNothing);
      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
      expect(await storedNoticeIds(tester, container), isEmpty);
    });

    testWidgets('a notice arriving under an open sheet waits until it closes', (
      tester,
    ) async {
      final container = await openEditorOfJoghurt(tester);

      await receive(tester, container, [removedList('Beta')]);

      expect(find.byType(SnackBar), findsNothing);
      expect(await storedNoticeIds(tester, container), hasLength(1));

      await closeSheet(tester);

      expect(find.text(shoppingList.editor.title), findsNothing);
      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
      expect(await storedNoticeIds(tester, container), isEmpty);

      await letMessageExpire(tester);

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('the clock message arriving under an open sheet still offers '
        'its explanation after closing', (tester) async {
      final container = await openEditorOfJoghurt(tester);
      await receive(tester, container, [rejection('clockAhead')]);
      expect(find.text(unappliedChanges.clockAhead), findsNothing);

      await closeSheet(tester);
      await tester.tap(find.text(unappliedChanges.more));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(MessageDialog),
          matching: find.text(unappliedChanges.clockDialog.message),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a notice whose turn after an undo comes under a sheet is '
        'shown once after the sheet closes', (tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );
      await swipeAwayShoppingItem(tester, 'Joghurt', advanceTime: false);
      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => insertSyncNotice(
          database,
          SyncNoticeKind.removedScope,
          scopeId: 'removed',
          label: 'Beta',
        ),
      );
      await settleShoppingWrite(tester, advanceTime: false);
      await tester.tap(find.text('Wocheneinkauf'));
      await pumpBounded(tester);
      expect(find.byType(ShoppingListSwitcherView), findsOneWidget);
      expect(find.text(shoppingList.deletion.undo), findsOneWidget);

      await tester.pump(deletionUndoDuration);
      await settleShoppingWrite(tester);

      expect(find.byType(SnackBar), findsNothing);
      expect(await storedNoticeIds(tester, container), hasLength(1));

      await closeSheet(tester);

      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
      expect(await storedNoticeIds(tester, container), isEmpty);

      await letMessageExpire(tester);

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('two messages covered by a dialog over the settings both '
        'return after it closes', (tester) async {
      final container = await openShoppingListTab(tester);
      final database = container.read(appDatabaseProvider);
      unawaited(container.read(appRouterProvider).push(const SettingsRoute()));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => database.transaction(() async {
          for (final notice in [removedList('Beta'), rejection('invalid')]) {
            await insertSyncNotice(
              database,
              notice.kind,
              scopeId: notice.scopeId,
              label: notice.label,
              reason: notice.reason,
            );
          }
        }),
      );
      await settleShoppingWrite(tester, advanceTime: false);
      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
      unawaited(
        showMessageDialog(
          tester.element(find.byType(SettingsPage)),
          icon: Icons.info,
          title: 'Title',
          message: 'Message',
          confirmLabel: 'Confirm',
        ),
      );

      await settleShoppingWrite(tester);

      expect(find.byType(SnackBar), findsNothing);
      expect(await storedNoticeIds(tester, container), hasLength(2));

      await tester.tap(find.text('Confirm'));
      await settleShoppingWrite(tester);

      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);

      await letMessageExpire(tester);

      expect(find.text(unappliedChanges.general), findsOneWidget);
      expect(await storedNoticeIds(tester, container), isEmpty);
    });

    testWidgets('a notice that arrived under a sheet is shown after a restart '
        'if the app ended before it closed', (tester) async {
      final container = await openEditorOfJoghurt(tester);
      final database = container.read(appDatabaseProvider);
      await receive(tester, container, [removedList('Beta')]);
      await tester.pumpWidget(const SizedBox());

      expect(await storedNoticeIds(tester, container), hasLength(1));

      await openShoppingListTab(
        tester,
        firstSyncCompleted: false,
        database: database,
      );
      await settleShoppingWrite(tester);

      expect(find.text(lists.unavailable(name: 'Beta')), findsOneWidget);
    });
  });
}
