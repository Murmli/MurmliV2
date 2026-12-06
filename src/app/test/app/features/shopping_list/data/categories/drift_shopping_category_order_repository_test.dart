import 'dart:convert';

import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/data/categories/shopping_category_order_repository.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/providers/categories/shopping_category_order_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../lists/drift_shopping_list_repository_test.dart' show throwsLimit;

Map<String, Object?> orderRecord(List<Object?> categories) => {
  'dataType': 'shoppingCategoryOrder',
  'id': personalScopeId,
  'fields': {'categories': categories},
};

void main() {
  late SyncTestHarness harness;
  late ShoppingCategoryOrderRepository repository;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [ShoppingCategoryOrderDataType()],
    );
    repository = harness.container.read(
      shoppingCategoryOrderRepositoryProvider,
    );
  });

  test('watchCategoryOrder emits the default order before the first round '
      'and without a stored order', () async {
    expect(await repository.watchCategoryOrder().first, MarketCategory.values);

    await harness.completeFirstRound();

    expect(await repository.watchCategoryOrder().first, MarketCategory.values);
  });

  test('watchCategoryOrder skips unknown and repeated keys and puts every '
      'missing category after its default predecessor', () async {
    await harness.completeFirstRound(
      records: [
        orderRecord(['dairy', 'toys', 'dairy', 'vegetables']),
      ],
    );

    final order = await repository.watchCategoryOrder().first;

    expect(order, hasLength(MarketCategory.values.length));
    expect(order.toSet(), MarketCategory.values.toSet());
    expect(order.first, MarketCategory.dairy);
    expect(
      order.indexOf(MarketCategory.meatAndFish),
      order.indexOf(MarketCategory.dairy) + 1,
    );
    expect(
      order.indexOf(MarketCategory.fruits),
      order.indexOf(MarketCategory.vegetables) + 1,
    );
  });

  test('watchCategoryOrder emits the new order when the server changes the '
      'stored one', () async {
    final reversedKeys = [
      for (final category in MarketCategory.values.reversed) category.key,
    ];
    await harness.completeFirstRound(records: [orderRecord(reversedKeys)]);
    final emissions = <List<MarketCategory>>[];
    final subscription = repository.watchCategoryOrder().listen(emissions.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(emissions.last, MarketCategory.values.reversed.toList());

    harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        scopes: [
          scopeBlock(
            personalScopeId,
            records: [
              orderRecord([
                for (final category in MarketCategory.values) category.key,
              ]),
            ],
          ),
        ],
      ),
    );
    expect(await harness.core.runRound(), roundOutcome);
    await pumpEventQueue();

    expect(emissions.last, MarketCategory.values);
  });

  List<MarketCategory> reordered() => [
    MarketCategory.frozen,
    ...MarketCategory.values.where(
      (category) => category != MarketCategory.frozen,
    ),
  ];

  Future<List<String>> readCommandKeys(int index) async {
    final command = (await harness.readCommands())[index];
    final fields = jsonDecode(command.fields!) as Map<String, Object?>;
    return (fields['categories']! as List<Object?>).cast<String>();
  }

  group('before the first completed sync', () {
    test('setCategoryOrder and resetCategoryOrder throw SyncNotReadyException '
        'and the default order stays', () async {
      await expectLater(
        repository.setCategoryOrder(reordered()),
        throwsA(isA<SyncNotReadyException>()),
      );
      await expectLater(
        repository.resetCategoryOrder(),
        throwsA(isA<SyncNotReadyException>()),
      );

      expect(await harness.readCommands(), isEmpty);
      expect(
        await repository.watchCategoryOrder().first,
        MarketCategory.values,
      );
    });

    test('setCategoryOrder with an incomplete order throws '
        'SyncNotReadyException and queues nothing', () async {
      await expectLater(
        repository.setCategoryOrder(MarketCategory.values.skip(1).toList()),
        throwsA(isA<SyncNotReadyException>()),
      );

      expect(await harness.readCommands(), isEmpty);
    });
  });

  group('setCategoryOrder', () {
    final invalidOrders = [
      ('an order without one category', MarketCategory.values.skip(1).toList()),
      (
        'an order with a category twice in place of another',
        [MarketCategory.fruits, ...MarketCategory.values.skip(1)],
      ),
      (
        'an order with an additional duplicate',
        [...MarketCategory.values, MarketCategory.dairy],
      ),
    ];
    for (final (description, order) in invalidOrders) {
      test('rejects $description with invalidValue, '
          'queues nothing and keeps the stored order', () async {
        await harness.completeFirstRound(
          records: [
            orderRecord(['dairy']),
          ],
        );
        final shownBefore = await repository.watchCategoryOrder().first;

        await expectLater(
          repository.setCategoryOrder(order),
          throwsLimit(ShoppingListLimit.invalidValue),
        );

        expect(await harness.readCommands(), isEmpty);
        expect(await repository.watchCategoryOrder().first, shownBefore);
      });
    }

    test('without a stored order creates the record in the personal scope '
        'with the record id equal to the scope id', () async {
      await harness.completeFirstRound();

      await repository.setCategoryOrder(reordered());

      final commands = await harness.readCommands();
      expect(commands, hasLength(1));
      expect(commands.single.kind, 'create');
      expect(commands.single.dataType, 'shoppingCategoryOrder');
      expect(commands.single.scopeId, personalScopeId);
      expect(commands.single.recordId, personalScopeId);
      expect(await readCommandKeys(0), [
        for (final category in reordered()) category.key,
      ]);
      expect(await repository.watchCategoryOrder().first, reordered());
    });

    test(
      'with a stored order sends the whole new order as setFields',
      () async {
        await harness.completeFirstRound(
          records: [
            orderRecord(['dairy']),
          ],
        );

        await repository.setCategoryOrder(reordered());

        final commands = await harness.readCommands();
        expect(commands, hasLength(1));
        expect(commands.single.kind, 'setFields');
        expect(commands.single.recordId, personalScopeId);
        expect(await readCommandKeys(0), [
          for (final category in reordered()) category.key,
        ]);
        expect(await repository.watchCategoryOrder().first, reordered());
      },
    );

    test('with the order shown from a stored one queues nothing', () async {
      await harness.completeFirstRound(
        records: [
          orderRecord(['dairy', 'toys']),
        ],
      );

      await repository.setCategoryOrder(
        await repository.watchCategoryOrder().first,
      );

      expect(await harness.readCommands(), isEmpty);
    });

    test('with the default order and no stored order queues nothing', () async {
      await harness.completeFirstRound();

      await repository.setCategoryOrder(MarketCategory.values);

      expect(await harness.readCommands(), isEmpty);
    });

    test(
      'with a stored empty list and another order sends setFields',
      () async {
        await harness.completeFirstRound(records: [orderRecord([])]);

        await repository.setCategoryOrder(reordered());

        expect((await harness.readCommands()).single.kind, 'setFields');
      },
    );

    test('keeps unknown stored keys at their place in the new order', () async {
      await harness.completeFirstRound(
        records: [
          orderRecord(['toys', 'vegetables', 'garden']),
        ],
      );

      await repository.setCategoryOrder(
        MarketCategory.values.reversed.toList(),
      );

      final keys = await readCommandKeys(0);
      expect(keys.first, 'toys');
      expect(keys[keys.indexOf('vegetables') + 1], 'garden');
      expect(keys.where((key) => MarketCategory.fromKey(key) != null), [
        for (final category in MarketCategory.values.reversed) category.key,
      ]);
    });
  });

  group('resetCategoryOrder', () {
    test('after a stored order sends an empty list and shows the default '
        'order', () async {
      await harness.completeFirstRound(
        records: [
          orderRecord(['dairy', 'toys']),
        ],
      );

      await repository.resetCategoryOrder();

      final commands = await harness.readCommands();
      expect(commands, hasLength(1));
      expect(commands.single.kind, 'setFields');
      expect(await readCommandKeys(0), isEmpty);
      expect(
        await repository.watchCategoryOrder().first,
        MarketCategory.values,
      );
    });

    test('without a stored order queues nothing', () async {
      await harness.completeFirstRound();

      await repository.resetCategoryOrder();

      expect(await harness.readCommands(), isEmpty);
    });

    test('with a stored empty list queues nothing', () async {
      await harness.completeFirstRound(records: [orderRecord([])]);

      await repository.resetCategoryOrder();

      expect(await harness.readCommands(), isEmpty);
    });

    test('queues no delete after any change of the order', () async {
      await harness.completeFirstRound();

      await repository.setCategoryOrder(reordered());
      await repository.resetCategoryOrder();

      expect(
        [for (final command in await harness.readCommands()) command.kind],
        ['create', 'setFields'],
      );
    });
  });
}
