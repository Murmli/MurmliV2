import 'dart:io';

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:flutter_test/flutter_test.dart';

const _familyByCategory = {
  MarketCategory.vegetables: CategoryTileFamily.green,
  MarketCategory.bakery: CategoryTileFamily.yellow,
  MarketCategory.cerealsAndMuesli: CategoryTileFamily.yellow,
  MarketCategory.vinegarAndOils: CategoryTileFamily.yellow,
  MarketCategory.beverages: CategoryTileFamily.teal,
  MarketCategory.fruits: CategoryTileFamily.red,
  MarketCategory.brothsAndSauces: CategoryTileFamily.red,
  MarketCategory.nuts: CategoryTileFamily.brown,
  MarketCategory.grainsAndPasta: CategoryTileFamily.brown,
  MarketCategory.petFood: CategoryTileFamily.brown,
  MarketCategory.dairy: CategoryTileFamily.blue,
  MarketCategory.householdGoods: CategoryTileFamily.blue,
  MarketCategory.frozen: CategoryTileFamily.cyan,
  MarketCategory.refrigerated: CategoryTileFamily.cyan,
  MarketCategory.personalCare: CategoryTileFamily.cyan,
  MarketCategory.bakingAndCooking: CategoryTileFamily.indigo,
  MarketCategory.meatAndFish: CategoryTileFamily.pink,
  MarketCategory.sweets: CategoryTileFamily.pink,
  MarketCategory.cannedGoods: CategoryTileFamily.slate,
  MarketCategory.miscellaneous: CategoryTileFamily.slate,
  MarketCategory.spices: CategoryTileFamily.lime,
  MarketCategory.snacks: CategoryTileFamily.purple,
};

void main() {
  group('MarketCategoryAppearance', () {
    test('every category has an icon file that exists', () {
      for (final category in MarketCategory.values) {
        expect(
          File(category.iconAsset).existsSync(),
          isTrue,
          reason: '${category.key} -> ${category.iconAsset}',
        );
      }
    });

    test('no two categories share an icon', () {
      final assets = MarketCategory.values.map(
        (category) => category.iconAsset,
      );

      expect(assets.toSet(), hasLength(MarketCategory.values.length));
    });

    test('every category is mapped to the family of the design board', () {
      expect(_familyByCategory, hasLength(MarketCategory.values.length));
      for (final category in MarketCategory.values) {
        expect(
          category.tileFamily,
          _familyByCategory[category],
          reason: category.key,
        );
      }
    });

    test('every tile family is used by at least one category', () {
      final used = MarketCategory.values.map((category) => category.tileFamily);

      expect(used.toSet(), CategoryTileFamily.values.toSet());
    });
  });
}
