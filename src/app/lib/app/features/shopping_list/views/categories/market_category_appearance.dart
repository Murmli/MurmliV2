import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../models/categories/market_category.dart';

extension MarketCategoryAppearance on MarketCategory {
  String get iconAsset => 'assets/icons/categories/${_iconFileName()}.svg';

  String _iconFileName() => switch (this) {
    MarketCategory.vegetables => 'vegetables',
    MarketCategory.fruits => 'fruits',
    MarketCategory.bakery => 'bakery',
    MarketCategory.refrigerated => 'refrigerated',
    MarketCategory.dairy => 'dairy',
    MarketCategory.meatAndFish => 'meat_and_fish',
    MarketCategory.grainsAndPasta => 'grains_and_pasta',
    MarketCategory.cannedGoods => 'canned_goods',
    MarketCategory.brothsAndSauces => 'broths_and_sauces',
    MarketCategory.spices => 'spices',
    MarketCategory.vinegarAndOils => 'vinegar_and_oils',
    MarketCategory.bakingAndCooking => 'baking_and_cooking',
    MarketCategory.cerealsAndMuesli => 'cereals_and_muesli',
    MarketCategory.nuts => 'nuts',
    MarketCategory.snacks => 'snacks',
    MarketCategory.sweets => 'sweets',
    MarketCategory.beverages => 'beverages',
    MarketCategory.householdGoods => 'household_goods',
    MarketCategory.personalCare => 'personal_care',
    MarketCategory.petFood => 'pet_food',
    MarketCategory.frozen => 'frozen',
    MarketCategory.miscellaneous => 'miscellaneous',
  };

  CategoryTileFamily get tileFamily => switch (this) {
    MarketCategory.vegetables => CategoryTileFamily.green,
    MarketCategory.bakery ||
    MarketCategory.cerealsAndMuesli ||
    MarketCategory.vinegarAndOils => CategoryTileFamily.yellow,
    MarketCategory.beverages => CategoryTileFamily.teal,
    MarketCategory.fruits ||
    MarketCategory.brothsAndSauces => CategoryTileFamily.red,
    MarketCategory.nuts ||
    MarketCategory.grainsAndPasta ||
    MarketCategory.petFood => CategoryTileFamily.brown,
    MarketCategory.dairy ||
    MarketCategory.householdGoods => CategoryTileFamily.blue,
    MarketCategory.frozen ||
    MarketCategory.refrigerated ||
    MarketCategory.personalCare => CategoryTileFamily.cyan,
    MarketCategory.bakingAndCooking => CategoryTileFamily.indigo,
    MarketCategory.meatAndFish ||
    MarketCategory.sweets => CategoryTileFamily.pink,
    MarketCategory.cannedGoods ||
    MarketCategory.miscellaneous => CategoryTileFamily.slate,
    MarketCategory.spices => CategoryTileFamily.lime,
    MarketCategory.snacks => CategoryTileFamily.purple,
  };
}
