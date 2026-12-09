import 'dart:convert';

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_actions_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/items/drift_shopping_item_repository_test.dart'
    show serverItem;
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;
import '../screen/shopping_list_screen_state_provider_test.dart'
    show startHarness;

void main() {
  late SyncTestHarness harness;
  late ShoppingItemActions actions;

  setUp(() async {
    harness = await startHarness();
    actions = harness.container.read(shoppingItemActionsProvider);
  });

  Future<void> completeFirstRoundWithItems() async {
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          items: [serverItem('item-1'), serverItem('item-2')],
        ),
      ],
    );
    await pumpEventQueue();
  }

  group('setChecked', () {
    test('queues the checked command and returns written', () async {
      await completeFirstRoundWithItems();

      final result = await actions.setChecked('item-1', checked: true);

      expect(result, const ShoppingWriteResult.written());
      final command = (await harness.readCommands()).single;
      expect(command.recordId, 'item-1');
      expect(jsonDecode(command.fields!), {'checked': true});
    });

    test('before the first sync returns notReady and writes nothing', () async {
      final result = await actions.setChecked('item-1', checked: true);

      expect(result, const ShoppingWriteResult.notReady());
      expect(await harness.readCommands(), isEmpty);
    });
  });

  group('update', () {
    Future<ShoppingWriteResult> updateFirstItem(String name) async {
      final original =
          (await harness.container
                  .read(shoppingItemRepositoryProvider)
                  .watchItems('list-a')
                  .first)
              .firstWhere((item) => item.id == 'item-1');
      return actions.update(
        original,
        ShoppingItemEdit(
          name: name,
          quantity: null,
          unitKey: null,
          category: MarketCategory.dairy,
        ),
      );
    }

    test('queues the changed name and returns written', () async {
      await completeFirstRoundWithItems();

      final result = await updateFirstItem('Oat milk');

      expect(result, const ShoppingWriteResult.written());
      final command = (await harness.readCommands()).single;
      expect(command.recordId, 'item-1');
      expect(jsonDecode(command.fields!), containsPair('name', 'Oat milk'));
    });

    test('with a name of 257 UTF-16 units returns itemNameTooLong and queues '
        'nothing', () async {
      await completeFirstRoundWithItems();

      final result = await updateFirstItem('x' * 257);

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(
          ShoppingListLimit.itemNameTooLong,
        ),
      );
      expect(await harness.readCommands(), isEmpty);
    });
  });

  group('delete', () {
    test('queues one delete command per known id', () async {
      await completeFirstRoundWithItems();

      final result = await actions.delete(['item-1', 'item-2']);

      expect(result, const ShoppingWriteResult.written());
      final commands = await harness.readCommands();
      expect(
        [for (final command in commands) command.kind],
        ['delete', 'delete'],
      );
      expect(
        {for (final command in commands) command.recordId},
        {'item-1', 'item-2'},
      );
    });

    test('before the first sync returns notReady and writes nothing', () async {
      final result = await actions.delete(['item-1']);

      expect(result, const ShoppingWriteResult.notReady());
      expect(await harness.readCommands(), isEmpty);
    });
  });
}
