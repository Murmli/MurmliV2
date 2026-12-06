import 'package:app/app/features/shopping_list/models/categories/category_order.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> keysOf(List<MarketCategory> categories) => [
  for (final category in categories) category.key,
];

void main() {
  group('resolveCategoryOrder', () {
    test('returns the default order without stored keys', () {
      expect(resolveCategoryOrder([]), MarketCategory.values);
    });

    test('keeps the stored order of known keys', () {
      final reversedKeys = keysOf(MarketCategory.values.reversed.toList());

      expect(
        resolveCategoryOrder(reversedKeys),
        MarketCategory.values.reversed.toList(),
      );
    });

    test('skips unknown and repeated keys and places each missing category '
        'after its predecessor in the default order', () {
      expect(
        keysOf(resolveCategoryOrder(['dairy', 'toys', 'dairy', 'vegetables'])),
        [
          'dairy',
          'meatAndFish',
          'grainsAndPasta',
          'cannedGoods',
          'brothsAndSauces',
          'spices',
          'vinegarAndOils',
          'bakingAndCooking',
          'cerealsAndMuesli',
          'nuts',
          'snacks',
          'sweets',
          'beverages',
          'householdGoods',
          'personalCare',
          'petFood',
          'frozen',
          'miscellaneous',
          'vegetables',
          'fruits',
          'bakery',
          'refrigerated',
        ],
      );
    });

    test(
      'puts the first category at the front when only others are stored',
      () {
        expect(
          resolveCategoryOrder(['miscellaneous']).first,
          MarketCategory.vegetables,
        );
      },
    );

    test('returns the default order when no stored key is known', () {
      expect(
        resolveCategoryOrder(['toys', 'garden', 'toys']),
        MarketCategory.values,
      );
    });
  });

  group('categoryKeysForStorage', () {
    final reordered = [
      MarketCategory.frozen,
      MarketCategory.vegetables,
      ...MarketCategory.values.where(
        (category) =>
            category != MarketCategory.frozen &&
            category != MarketCategory.vegetables,
      ),
    ];

    test('returns the keys of the categories without stored keys', () {
      expect(categoryKeysForStorage(reordered, []), keysOf(reordered));
    });

    test('keeps an unknown key after the key it followed and at the front '
        'without one', () {
      expect(
        categoryKeysForStorage(reordered, ['toys', 'vegetables', 'garden']),
        [
          'toys',
          'frozen',
          'vegetables',
          'garden',
          ...keysOf(reordered).skip(2),
        ],
      );
    });

    test('keeps consecutive unknown keys in their stored order', () {
      expect(
        categoryKeysForStorage(reordered, ['vegetables', 'toys', 'garden']),
        [
          'frozen',
          'vegetables',
          'toys',
          'garden',
          ...keysOf(reordered).skip(2),
        ],
      );
    });

    test('keeps a repeated unknown key once', () {
      expect(categoryKeysForStorage(reordered, ['toys', 'toys']), [
        'toys',
        ...keysOf(reordered),
      ]);
    });
  });
}
