import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/shopping_list/data/parser/mock_shopping_item_parser.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_parser_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/widgets/screen/shopping_list_screen.dart';
import 'package:app/app/ui_kit/components/inputs/select_field.dart';
import 'package:app/i18n/strings.g.dart';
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
  List<Override> overrides = const [],
}) async {
  final container = await pumpApp(
    tester,
    storedPreferences: storedPreferences,
    database: database,
    flavor: flavor,
    debugBuild: debugBuild,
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

Future<void> settleShoppingWrite(WidgetTester tester) async {
  for (var round = 0; round < 5; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await pumpBounded(tester);
  }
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

Future<void> waitForCheckedItemsToMove(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 1500));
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
}) async {
  final container = await openShoppingListTab(
    tester,
    storedPreferences: {
      PreferenceKeys.shoppingListCheckedExpanded: isCheckedSectionExpanded,
    },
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
