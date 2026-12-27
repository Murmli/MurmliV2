import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_choices.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_choices_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/checked_section_expanded_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/shopping_list_screen_state_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

Map<String, Object?> itemOf(
  String itemId,
  String name,
  MarketCategory category, {
  bool checked = false,
  int changedAt = 1,
}) => {
  'dataType': 'shoppingListItem',
  'id': itemId,
  'fields': {
    'name': name,
    'category': category.key,
    'checked': checked,
    'language': 'en',
    'createdAt': 1,
    'changedAt': changedAt,
  },
};

Future<SyncTestHarness> startHarness() async {
  final harness = await SyncTestHarness.start(
    dataTypes: const [
      ShoppingListDataType(),
      ShoppingListItemDataType(),
      ShoppingCategoryOrderDataType(),
    ],
  );
  harness.container
    ..listen(openedShoppingListProvider, (_, _) {})
    ..listen(shoppingListScreenStateProvider, (_, _) {})
    ..listen(shoppingListChoicesProvider, (_, _) {});
  return harness;
}

ShoppingListScreenOpened openedStateOf(SyncTestHarness harness) =>
    harness.container.read(shoppingListScreenStateProvider)
        as ShoppingListScreenOpened;

void main() {
  test('screen state is loading before the first round', () async {
    final harness = await startHarness();

    expect(
      harness.container.read(shoppingListScreenStateProvider),
      const ShoppingListScreenState.loading(),
    );
  });

  test('screen state is noList after a first round without lists', () async {
    final harness = await startHarness();

    await harness.completeFirstRound();
    await pumpEventQueue();

    expect(
      harness.container.read(shoppingListScreenStateProvider),
      const ShoppingListScreenState.noList(),
    );
  });

  test('screen state groups the open items of the opened list by the default '
      'category order and separates the checked items', () async {
    final harness = await startHarness();

    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Wocheneinkauf',
          items: [
            itemOf('item-1', 'Milk', MarketCategory.dairy),
            itemOf('item-2', 'Bread', MarketCategory.bakery),
            itemOf(
              'item-3',
              'Rice',
              MarketCategory.grainsAndPasta,
              checked: true,
            ),
          ],
        ),
      ],
    );
    await pumpEventQueue();

    final state = openedStateOf(harness);
    expect(state.listId, 'list-a');
    expect(state.name, 'Wocheneinkauf');
    expect(state.isOwned, isTrue);
    expect(
      [for (final group in state.groups) group.category],
      [MarketCategory.bakery, MarketCategory.dairy],
    );
    expect(
      [
        for (final group in state.groups)
          [for (final item in group.items) item.name],
      ],
      [
        ['Bread'],
        ['Milk'],
      ],
    );
    expect([for (final item in state.checkedItems) item.name], ['Rice']);
    expect(state.checkedExpanded, isFalse);
    expect(state.openItemCount, 2);
    expect(state.checkedItemCount, 1);
  });

  test('toggling the checked section flips checkedExpanded of the opened '
      'state', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(scopes: [listBlock('list-a', 'Alpha')]);
    await pumpEventQueue();

    await harness.container
        .read(checkedSectionExpandedProvider.notifier)
        .toggle();

    expect(openedStateOf(harness).checkedExpanded, isTrue);
  });

  test('deleting the only list turns the screen state into noList', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          items: [itemOf('item-1', 'Milk', MarketCategory.dairy)],
        ),
      ],
    );
    await pumpEventQueue();
    expect(openedStateOf(harness).listId, 'list-a');

    await harness.container
        .read(openedShoppingListProvider.notifier)
        .deleteList('list-a');
    await pumpEventQueue();

    expect(
      harness.container.read(shoppingListScreenStateProvider),
      const ShoppingListScreenState.noList(),
    );
  });

  test('choices are null before the first round and list the summaries with '
      'the opened id after it', () async {
    final harness = await startHarness();
    expect(harness.container.read(shoppingListChoicesProvider), isNull);

    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          items: [itemOf('item-1', 'Milk', MarketCategory.dairy)],
        ),
      ],
    );
    await pumpEventQueue();

    expect(
      harness.container.read(shoppingListChoicesProvider),
      const ShoppingListChoices(
        lists: [
          ShoppingListSummary(
            id: 'list-a',
            name: 'Alpha',
            openItemCount: 1,
            itemCount: 1,
            isOwned: true,
            isShared: false,
          ),
        ],
        openedListId: 'list-a',
        canCreateList: true,
        isAtOwnListLimit: false,
      ),
    );
  });
}
