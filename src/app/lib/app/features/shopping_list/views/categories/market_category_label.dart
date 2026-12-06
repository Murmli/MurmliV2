import '../../../../../i18n/strings.g.dart';
import '../../models/categories/market_category.dart';

String marketCategoryLabel(Translations translations, MarketCategory category) {
  final categories = translations.shoppingList.categories;
  return switch (category) {
    MarketCategory.vegetables => categories.vegetables,
    MarketCategory.fruits => categories.fruits,
    MarketCategory.bakery => categories.bakery,
    MarketCategory.refrigerated => categories.refrigerated,
    MarketCategory.dairy => categories.dairy,
    MarketCategory.meatAndFish => categories.meatAndFish,
    MarketCategory.grainsAndPasta => categories.grainsAndPasta,
    MarketCategory.cannedGoods => categories.cannedGoods,
    MarketCategory.brothsAndSauces => categories.brothsAndSauces,
    MarketCategory.spices => categories.spices,
    MarketCategory.vinegarAndOils => categories.vinegarAndOils,
    MarketCategory.bakingAndCooking => categories.bakingAndCooking,
    MarketCategory.cerealsAndMuesli => categories.cerealsAndMuesli,
    MarketCategory.nuts => categories.nuts,
    MarketCategory.snacks => categories.snacks,
    MarketCategory.sweets => categories.sweets,
    MarketCategory.beverages => categories.beverages,
    MarketCategory.householdGoods => categories.householdGoods,
    MarketCategory.personalCare => categories.personalCare,
    MarketCategory.petFood => categories.petFood,
    MarketCategory.frozen => categories.frozen,
    MarketCategory.miscellaneous => categories.miscellaneous,
  };
}
