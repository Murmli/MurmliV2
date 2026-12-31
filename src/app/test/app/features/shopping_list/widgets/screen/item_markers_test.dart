import 'dart:async';

import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/checked_section_expanded_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/collapsed_shopping_categories_provider.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_item_menu_view.dart';
import 'package:app/app/ui_kit/components/lists/record_markers.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../helpers/reduced_motion.dart';
import '../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../helpers/shopping_list/shared_list_tab.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../data/items/drift_shopping_item_repository_test.dart'
    show serverItem;
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

const _listId = 'list';
const _rawText = 'bananen, brot und tomaten';

void main() {
  const settlingTime = Duration(seconds: 2);
  final translations = AppLocale.de.buildSync().shoppingList;
  late FakeInvitationServer server;

  setUp(() => server = FakeInvitationServer());

  void answerWithItems(List<Map<String, Object?>> items) =>
      server.scopes = [listBlock(_listId, 'Wocheneinkauf', items: items)];

  Map<String, Object?> rawItem(String itemId, {String name = _rawText}) =>
      serverItem(
        itemId,
        name: name,
        category: 'miscellaneous',
        aiPending: true,
      );

  Future<ProviderContainer> openList(
    WidgetTester tester, {
    List<Map<String, Object?>> items = const [],
  }) {
    disableAnimations(tester);
    return openSharedListTab(
      tester,
      server,
      scopes: [listBlock(_listId, 'Wocheneinkauf', items: items)],
      listId: _listId,
    );
  }

  Future<String> addItem(
    WidgetTester tester,
    ProviderContainer container,
    String name,
  ) async {
    final itemIds = await tester.runAsync(
      () => container.read(shoppingItemRepositoryProvider).addItems(_listId, [
        NewShoppingItem(name: name, category: MarketCategory.miscellaneous),
      ], language: 'de'),
    );
    await settleShoppingWrite(tester, advanceTime: false);
    return itemIds!.single;
  }

  Future<void> syncNow(WidgetTester tester, ProviderContainer container) async {
    await tester.runAsync(container.read(syncCoreProvider).runRound);
    await settleShoppingWrite(tester, advanceTime: false);
  }

  Set<RecordMarker> markersOf(WidgetTester tester, String name) {
    final markers = find.descendant(
      of: find.widgetWithText(ShoppingItemRow, name),
      matching: find.byType(RecordMarkers),
    );
    expect(find.widgetWithText(ShoppingItemRow, name), findsOneWidget);
    return markers.evaluate().isEmpty
        ? {}
        : tester.widget<RecordMarkers>(markers).markers;
  }

  testWidgets('an item synced within two seconds never shows as only on this '
      'device, just as waiting for the AI', (tester) async {
    final container = await openList(tester);
    final itemId = await addItem(tester, container, _rawText);
    expect(markersOf(tester, _rawText), isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(markersOf(tester, _rawText), isEmpty);

    answerWithItems([rawItem(itemId)]);
    await syncNow(tester, container);

    expect(markersOf(tester, _rawText), {RecordMarker.awaitingAi});
    await tester.pump(settlingTime);
    expect(markersOf(tester, _rawText), {RecordMarker.awaitingAi});
  });

  testWidgets('an unsynced item shows as only on this device together with the '
      'status line, and its menu says so', (tester) async {
    final container = await openList(tester);
    await addItem(tester, container, _rawText);

    await tester.pump(settlingTime - const Duration(milliseconds: 1));
    expect(find.textContaining('1 wartet'), findsNothing);
    expect(markersOf(tester, _rawText), isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    expect(find.textContaining('1 wartet'), findsOneWidget);
    expect(markersOf(tester, _rawText), {RecordMarker.onlyOnDevice});

    await tester.tap(find.text(_rawText));
    await pumpBounded(tester);

    expect(
      find.descendant(
        of: find.byType(ShoppingItemMenuView),
        matching: find.text('Nur auf diesem Gerät'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('while the status line shows offline a new item is marked at '
      'once', (tester) async {
    final container = await openList(tester);
    container.read(networkAvailableProvider.notifier).state = false;
    await tester.pump();

    await addItem(tester, container, _rawText);

    expect(
      find.text(translations.categorySection(name: 'Verschiedenes', count: 1)),
      findsOneWidget,
    );
    expect(markersOf(tester, _rawText), {RecordMarker.onlyOnDevice});
  });

  testWidgets('checking an item that waits for the AI without a network shows '
      'both markers once the hold has ended', (tester) async {
    final container = await openList(tester, items: [rawItem('raw')]);
    await tester.runAsync(
      container.read(checkedSectionExpandedProvider.notifier).toggle,
    );
    container.read(networkAvailableProvider.notifier).state = false;
    await tester.pump();

    await tester.tap(
      find.bySemanticsLabel(translations.checkItem(name: _rawText)),
    );
    await settleShoppingWrite(tester, advanceTime: false);
    await tester.pump(checkCommandHold - const Duration(milliseconds: 1));
    await settleShoppingWrite(tester, advanceTime: false);
    expect(markersOf(tester, _rawText), {RecordMarker.awaitingAi});

    await tester.pump(const Duration(milliseconds: 1));
    await settleShoppingWrite(tester, advanceTime: false);
    expect(markersOf(tester, _rawText), {
      RecordMarker.onlyOnDevice,
      RecordMarker.awaitingAi,
    });
  });

  testWidgets('the answer of the server removes the marker of its item while '
      'another item keeps waiting', (tester) async {
    final container = await openList(tester);
    container.read(networkAvailableProvider.notifier).state = false;
    await tester.pump();
    final milkId = await addItem(tester, container, 'Milch');
    answerWithItems([serverItem(milkId, name: 'Milch')]);
    final gate = server.syncGate = Completer();
    unawaited(container.read(syncCoreProvider).runRound());
    await settleShoppingWrite(tester, advanceTime: false);
    await addItem(tester, container, 'Brot');
    for (final name in ['Milch', 'Brot']) {
      expect(markersOf(tester, name), {RecordMarker.onlyOnDevice});
    }

    gate.complete();
    await settleJoining(tester);

    expect(markersOf(tester, 'Milch'), isEmpty);
    expect(markersOf(tester, 'Brot'), {RecordMarker.onlyOnDevice});
  });

  testWidgets('the result of the AI replaces the item without markers and '
      'leaves a collapsed category collapsed', (tester) async {
    final container = await openList(tester, items: [rawItem('raw')]);
    expect(markersOf(tester, _rawText), {RecordMarker.awaitingAi});
    await tester.runAsync(
      () => container
          .read(collapsedShoppingCategoriesProvider.notifier)
          .toggle(MarketCategory.bakery),
    );

    answerWithItems([
      serverItem('raw', name: 'Tomaten', category: 'vegetables'),
      serverItem('bananas', name: 'Bananen', category: 'fruits'),
      serverItem('bread', name: 'Brot', category: 'bakery'),
    ]);
    await syncNow(tester, container);

    final bakery = find.text(
      translations.categorySection(
        name: translations.categories.bakery,
        count: 1,
      ),
    );
    expect(find.text(_rawText), findsNothing);
    expect(markersOf(tester, 'Tomaten'), isEmpty);
    expect(markersOf(tester, 'Bananen'), isEmpty);
    expect(bakery, findsOneWidget);
    expect(find.text('Brot'), findsNothing);

    await tester.tap(bakery);
    await settleShoppingWrite(tester, advanceTime: false);
    expect(markersOf(tester, 'Brot'), isEmpty);
  });

  testWidgets('an item the AI leaves alone only loses its marker', (
    tester,
  ) async {
    final container = await openList(tester, items: [rawItem('raw')]);

    answerWithItems([
      serverItem('raw', name: _rawText, category: 'miscellaneous'),
    ]);
    await syncNow(tester, container);

    expect(
      find.text(translations.categorySection(name: 'Verschiedenes', count: 1)),
      findsOneWidget,
    );
    expect(markersOf(tester, _rawText), isEmpty);
  });
}
