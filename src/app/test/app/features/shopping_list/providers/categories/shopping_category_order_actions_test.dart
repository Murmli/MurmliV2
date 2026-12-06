import 'dart:convert';

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/categories/shopping_category_order_actions_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';

void main() {
  late SyncTestHarness harness;
  late ShoppingCategoryOrderActions actions;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [ShoppingCategoryOrderDataType()],
    );
    actions = harness.container.read(shoppingCategoryOrderActionsProvider);
  });

  group('change', () {
    test('with all 22 categories reversed queues one category order command '
        'and returns written', () async {
      await harness.completeFirstRound();
      final reversed = MarketCategory.values.reversed.toList();

      final result = await actions.change(reversed);

      expect(result, const ShoppingWriteResult.written());
      final command = (await harness.readCommands()).single;
      expect(command.dataType, 'shoppingCategoryOrder');
      expect(
        (jsonDecode(command.fields!) as Map<String, Object?>)['categories'],
        [for (final category in reversed) category.key],
      );
    });

    test(
      'with 21 categories returns invalidValue and queues nothing',
      () async {
        await harness.completeFirstRound();

        final result = await actions.change(
          MarketCategory.values.skip(1).toList(),
        );

        expect(
          result,
          const ShoppingWriteResult.limitExceeded(
            ShoppingListLimit.invalidValue,
          ),
        );
        expect(await harness.readCommands(), isEmpty);
      },
    );
  });

  group('reset', () {
    test('before the first sync returns notReady and queues nothing', () async {
      final result = await actions.reset();

      expect(result, const ShoppingWriteResult.notReady());
      expect(await harness.readCommands(), isEmpty);
    });

    test(
      'with a stored order queues the empty order and returns written',
      () async {
        await harness.completeFirstRound(
          records: [
            {
              'dataType': 'shoppingCategoryOrder',
              'id': personalScopeId,
              'fields': {
                'categories': ['dairy', 'vegetables'],
              },
            },
          ],
        );

        final result = await actions.reset();

        expect(result, const ShoppingWriteResult.written());
        final command = (await harness.readCommands()).single;
        expect(
          (jsonDecode(command.fields!) as Map<String, Object?>)['categories'],
          isEmpty,
        );
      },
    );
  });
}
