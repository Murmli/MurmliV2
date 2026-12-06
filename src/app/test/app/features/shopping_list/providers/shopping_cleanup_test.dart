import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/screen/cleanup_preview.dart';
import 'package:app/app/features/shopping_list/models/screen/cleanup_scope.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_actions_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/sync/sync_test_setup.dart';
import '../data/lists/drift_shopping_list_repository_test.dart' show listBlock;
import 'screen/shopping_list_screen_state_provider_test.dart'
    show itemOf, openedStateOf, startHarness;

void main() {
  late SyncTestHarness harness;

  setUp(() async {
    harness = await startHarness();
  });

  Future<void> completeFirstRoundWithItems() async {
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          items: [
            itemOf('item-1', 'Milk', MarketCategory.dairy),
            itemOf('item-2', 'Bread', MarketCategory.bakery),
            itemOf(
              'item-3',
              'Rice',
              MarketCategory.grainsAndPasta,
              checked: true,
            ),
            itemOf(
              'item-4',
              'Pasta',
              MarketCategory.grainsAndPasta,
              checked: true,
            ),
          ],
        ),
      ],
    );
    await pumpEventQueue();
  }

  CleanupPreview previewOf(CleanupScope scope) =>
      buildCleanupPreview(openedStateOf(harness), scope)!;

  Future<ShoppingWriteResult> confirm(CleanupPreview preview) => harness
      .container
      .read(shoppingItemActionsProvider)
      .confirmCleanup(preview);

  test('confirming clearing the list deletes exactly the previewed items, '
      'keeps an item added afterwards and writes no category order', () async {
    await completeFirstRoundWithItems();
    final preview = previewOf(CleanupScope.all);
    final addedIds = await harness.container
        .read(shoppingItemRepositoryProvider)
        .addItems('list-a', const [
          NewShoppingItem(name: 'Butter', category: MarketCategory.dairy),
        ], language: 'en');
    await pumpEventQueue();

    final result = await confirm(preview);

    expect(result, const ShoppingWriteResult.written());
    final commands = await harness.readCommands();
    final deletes = commands.where((command) => command.kind == 'delete');
    expect(
      {for (final command in deletes) command.recordId},
      {'item-1', 'item-2', 'item-3', 'item-4'},
    );
    expect(deletes, hasLength(4));
    expect(
      commands.any((command) => command.dataType == 'shoppingCategoryOrder'),
      isFalse,
    );
    final remaining = await harness.container
        .read(shoppingItemRepositoryProvider)
        .watchItems('list-a')
        .first;
    expect([for (final item in remaining) item.id], addedIds);
  });

  test('confirming a checked-only cleanup skips an item the server removed '
      'in between', () async {
    await completeFirstRoundWithItems();
    final preview = previewOf(CleanupScope.checkedOnly);
    expect(preview.itemIds, unorderedEquals(['item-3', 'item-4']));
    harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        scopes: [
          scopeBlock(
            'list-a',
            kind: 'shoppingList',
            deletedRecords: [
              {'dataType': 'shoppingListItem', 'id': 'item-3'},
            ],
          ),
        ],
      ),
    );
    await harness.core.runRound();
    await pumpEventQueue();

    final result = await confirm(preview);

    expect(result, const ShoppingWriteResult.written());
    final commands = await harness.readCommands();
    expect([for (final command in commands) command.kind], ['delete']);
    expect(commands.single.recordId, 'item-4');
  });

  test('confirming a checked-only cleanup keeps an item unchecked after the '
      'preview', () async {
    await completeFirstRoundWithItems();
    final preview = previewOf(CleanupScope.checkedOnly);
    await harness.container
        .read(shoppingItemActionsProvider)
        .setChecked('item-3', checked: false);
    await pumpEventQueue();

    final result = await confirm(preview);

    expect(result, const ShoppingWriteResult.written());
    final commands = await harness.readCommands();
    expect(
      [
        for (final command in commands.where(
          (command) => command.kind == 'delete',
        ))
          command.recordId,
      ],
      ['item-4'],
    );
    final remaining = await harness.container
        .read(shoppingItemRepositoryProvider)
        .watchItems('list-a')
        .first;
    expect([
      for (final item in remaining) item.id,
    ], unorderedEquals(['item-1', 'item-2', 'item-3']));
  });
}
