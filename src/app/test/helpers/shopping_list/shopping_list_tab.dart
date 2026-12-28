import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/sync/sync_notice.dart';
import 'package:app/app/features/shopping_list/data/parser/mock_shopping_item_parser.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_parser_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/features/shopping_list/widgets/screen/shopping_list_screen.dart';
import 'package:app/app/ui_kit/components/inputs/select_field.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

import '../pump/pump_app.dart';

const shoppingListTestAccount = Account(id: 'account');

final _instantParser = shoppingItemParserProvider.overrideWithValue(
  const MockShoppingItemParser(delay: Duration.zero),
);

Future<ProviderContainer> openShoppingListTab(
  WidgetTester tester, {
  bool firstSyncCompleted = true,
  bool networkAvailable = true,
  Map<String, Object> storedPreferences = const {},
  AppDatabase? database,
  Flavor? flavor,
  bool? debugBuild,
  Clock? clock,
  List<Override> overrides = const [],
}) async {
  final container = await pumpApp(
    tester,
    storedPreferences: storedPreferences,
    database: database,
    flavor: flavor,
    debugBuild: debugBuild,
    clock: clock,
    signedInAccount: shoppingListTestAccount,
    firstSyncCompleted: firstSyncCompleted,
    overrides: [_instantParser, ...overrides],
  );
  container.read(networkAvailableProvider.notifier).state = networkAvailable;
  await tester.tap(
    find.text(AppLocale.de.buildSync().home.tabs.shoppingList.label),
  );
  await tester.pumpAndSettle();
  return container;
}

(BuildContext, WidgetRef) shoppingListScreenContext(WidgetTester tester) {
  final element = tester.element(
    find.byType(ShoppingListScreen, skipOffstage: false),
  );
  return (element, element as WidgetRef);
}

/// With [advanceTime] false the fake clock stays where the write started.
Future<void> settleShoppingWrite(
  WidgetTester tester, {
  bool advanceTime = true,
}) async {
  for (var round = 0; round < 5; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    if (advanceTime) {
      await pumpBounded(tester);
    } else {
      await tester.pump();
    }
  }
}

/// With [advanceTime] false it stops on the first frame that offers the undo,
/// so the undo time starts at the fake time the test continues from.
Future<void> swipeAwayShoppingItem(
  WidgetTester tester,
  String name, {
  bool advanceTime = true,
}) async {
  await tester.drag(find.text(name), const Offset(-400, 0));
  if (advanceTime) {
    await settleShoppingWrite(tester);
    return;
  }
  final undo = find.text(AppLocale.de.buildSync().shoppingList.deletion.undo);
  for (var frame = 0; frame < 60 && undo.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> undoShoppingDeletion(WidgetTester tester) async {
  await tester.tap(
    find.text(AppLocale.de.buildSync().shoppingList.deletion.undo),
  );
  await settleShoppingWrite(tester);
}

Future<List<String>> readSyncCommandKinds(
  WidgetTester tester,
  AppDatabase database, {
  String? recordId,
}) async {
  final commands = await tester.runAsync(
    () => database.select(database.syncCommands).get(),
  );
  return [
    for (final command in commands!)
      if (recordId == null || command.recordId == recordId) command.kind,
  ];
}

/// Pumps frames like `pumpAndSettle`, but for at most [maximum]: the countdown
/// of the undo snack bar keeps scheduling frames, and settling through it
/// would also run the snack bar out.
Future<void> pumpBounded(
  WidgetTester tester, {
  Duration maximum = const Duration(milliseconds: 400),
}) async {
  const step = Duration(milliseconds: 100);
  await tester.pump();
  for (
    var elapsed = Duration.zero;
    tester.binding.hasScheduledFrame && elapsed < maximum;
    elapsed += step
  ) {
    await tester.pump(step);
  }
}

Future<int> insertSyncNotice(
  AppDatabase database,
  SyncNoticeKind kind, {
  required String scopeId,
  String? label,
  String? reason,
}) => database
    .into(database.syncNotices)
    .insert(
      SyncNoticesCompanion.insert(
        kind: kind.name,
        scopeId: scopeId,
        label: Value(label),
        reason: Value(reason),
        createdAt: 0,
      ),
    );

Future<List<int>> readSyncNoticeIds(
  WidgetTester tester,
  AppDatabase database,
) async {
  final notices = await tester.runAsync(
    () => database.select(database.syncNotices).get(),
  );
  return [for (final notice in notices!) notice.id];
}

Future<void> waitForCheckedItemsToMove(WidgetTester tester) async {
  await tester.pump(checkedItemHoldDuration);
  await tester.pumpAndSettle();
}

Future<String> createShoppingList(
  WidgetTester tester,
  ProviderContainer container,
  String name,
) async {
  final listId = await tester.runAsync(
    () => container.read(shoppingListRepositoryProvider).createList(name),
  );
  await tester.pumpAndSettle();
  return listId!;
}

Future<ProviderContainer> openShoppingListTabWithItems(
  WidgetTester tester, {
  required List<String> openNames,
  required List<String> checkedNames,
  bool isCheckedSectionExpanded = false,
  Clock? clock,
}) async {
  final container = await openShoppingListTab(
    tester,
    storedPreferences: {
      PreferenceKeys.shoppingListCheckedExpanded: isCheckedSectionExpanded,
    },
    clock: clock,
  );
  final listId = await createShoppingList(tester, container, 'Wocheneinkauf');
  final itemIds = await tester.runAsync(
    () => container.read(shoppingItemRepositoryProvider).addItems(listId, [
      for (final name in [...openNames, ...checkedNames])
        NewShoppingItem(name: name, category: MarketCategory.miscellaneous),
    ], language: 'de'),
  );
  for (final itemId in itemIds!.skip(openNames.length)) {
    await tester.runAsync(
      () => container
          .read(shoppingItemRepositoryProvider)
          .setChecked(itemId, checked: true),
    );
  }
  await tester.pumpAndSettle();
  return container;
}

Future<void> openShoppingItemEditorFromList(
  WidgetTester tester,
  String itemName,
) async {
  final translations = AppLocale.de.buildSync().shoppingList;
  await tester.tap(find.text(itemName));
  await tester.pumpAndSettle();
  await tester.tap(find.text(translations.item.edit));
  await tester.pumpAndSettle();
}

Future<void> openCategorySheetFromEditor(WidgetTester tester) async {
  await tester.tap(find.byType(SelectField));
  await tester.pumpAndSettle();
}

Future<List<String>> storedItemNames(
  WidgetTester tester,
  ProviderContainer container,
) async {
  final listId = container.read(openedShoppingListProvider).listId!;
  final items = await tester.runAsync(
    () => container.read(shoppingItemsProvider(listId).future),
  );
  return [for (final item in items!) item.name];
}

Finder inSwitcher(Finder finder) => find.descendant(
  of: find.byType(ShoppingListSwitcherView),
  matching: finder,
);
