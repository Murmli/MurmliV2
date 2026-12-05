import 'package:app/app/features/shopping_list/data/shopping_category_order_repository.dart';
import 'package:app/app/features/shopping_list/models/market_category.dart';
import 'package:app/app/features/shopping_list/providers/shopping_category_order_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/sync/sync_test_setup.dart';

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
}
