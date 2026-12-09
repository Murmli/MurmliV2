import 'dart:async';
import 'dart:convert';

import 'package:app/app/features/shopping_list/data/categories/shopping_category_order_repository.dart';
import 'package:app/app/features/shopping_list/data/shopping_list_exceptions.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/categories/shopping_category_order_actions_provider.dart';
import 'package:app/app/features/shopping_list/providers/categories/shopping_category_order_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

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

  group('serial writes', () {
    late HeldCategoryOrderRepository repository;
    late ShoppingCategoryOrderActions heldActions;
    final reversed = MarketCategory.values.reversed.toList();

    setUp(() {
      repository = HeldCategoryOrderRepository();
      final container = ProviderContainer.test(
        overrides: [
          shoppingCategoryOrderRepositoryProvider.overrideWithValue(repository),
        ],
      );
      heldActions = container.read(shoppingCategoryOrderActionsProvider);
    });

    test('a second change reaches the repository only after the first one '
        'completed, in call order', () async {
      final first = heldActions.change(MarketCategory.values);
      final second = heldActions.change(reversed);
      await pumpEventQueue();

      expect(repository.calls, ['set ${MarketCategory.values.length}']);
      expect(repository.orders, [MarketCategory.values]);

      repository.completeNext();
      await pumpEventQueue();

      expect(repository.orders, [MarketCategory.values, reversed]);
      repository.completeNext();
      expect(await first, const ShoppingWriteResult.written());
      expect(await second, const ShoppingWriteResult.written());
    });

    test('a limit failure of the first write does not block the second '
        'one', () async {
      final first = heldActions.change(MarketCategory.values);
      final second = heldActions.change(reversed);
      await pumpEventQueue();

      repository.failNext(
        const ShoppingListLimitExceededException(
          ShoppingListLimit.invalidValue,
        ),
      );
      await pumpEventQueue();
      repository.completeNext();

      expect(
        await first,
        const ShoppingWriteResult.limitExceeded(ShoppingListLimit.invalidValue),
      );
      expect(await second, const ShoppingWriteResult.written());
      expect(repository.orders, [MarketCategory.values, reversed]);
    });

    test('reset queues behind a pending change', () async {
      final change = heldActions.change(reversed);
      final reset = heldActions.reset();
      await pumpEventQueue();

      expect(repository.calls, ['set ${reversed.length}']);

      repository.completeNext();
      await pumpEventQueue();

      expect(repository.calls, ['set ${reversed.length}', 'reset']);
      repository.completeNext();
      expect(await change, const ShoppingWriteResult.written());
      expect(await reset, const ShoppingWriteResult.written());
    });
  });
}

class HeldCategoryOrderRepository implements ShoppingCategoryOrderRepository {
  final calls = <String>[];
  final orders = <List<MarketCategory>>[];
  final _pending = <Completer<void>>[];

  void completeNext() => _pending.removeAt(0).complete();

  void failNext(Object error) => _pending.removeAt(0).completeError(error);

  @override
  Stream<List<MarketCategory>> watchCategoryOrder() => const Stream.empty();

  @override
  Future<void> setCategoryOrder(List<MarketCategory> categories) {
    calls.add('set ${categories.length}');
    orders.add(categories);
    return _hold();
  }

  @override
  Future<void> resetCategoryOrder() {
    calls.add('reset');
    return _hold();
  }

  Future<void> _hold() {
    final completer = Completer<void>();
    _pending.add(completer);
    return completer.future;
  }
}
