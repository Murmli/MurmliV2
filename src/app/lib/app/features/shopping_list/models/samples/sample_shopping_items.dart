import '../../../../../i18n/strings.g.dart';
import '../categories/market_category.dart';
import '../items/measurement_unit.dart';
import '../items/new_shopping_item.dart';
import '../items/recipe_link.dart';

List<({NewShoppingItem item, bool checked})> sampleShoppingItems(
  Translations translations, {
  required String recipeId,
}) {
  final samples = translations.shoppingList.samples;
  final recipeLink = RecipeLink(
    recipeId: recipeId,
    recipeName: samples.recipeName,
  );
  return [
    (
      item: NewShoppingItem(
        name: samples.bellPeppers,
        category: MarketCategory.vegetables,
        quantity: 3,
        unit: MeasurementUnit.piece,
        recipeLink: recipeLink,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.onions,
        category: MarketCategory.vegetables,
        quantity: 1,
        unit: MeasurementUnit.kilogram,
        recipeLink: recipeLink,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.potatoes,
        category: MarketCategory.vegetables,
        quantity: 2,
        unit: MeasurementUnit.kilogram,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.apples,
        category: MarketCategory.fruits,
        quantity: 6,
        unit: MeasurementUnit.piece,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.bananas,
        category: MarketCategory.fruits,
        quantity: 5,
        unit: MeasurementUnit.piece,
      ),
      checked: true,
    ),
    (
      item: NewShoppingItem(
        name: samples.wholegrainBread,
        category: MarketCategory.bakery,
        quantity: 1,
        unit: MeasurementUnit.piece,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.eggs,
        category: MarketCategory.refrigerated,
        quantity: 6,
        unit: MeasurementUnit.piece,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.sourCream,
        category: MarketCategory.dairy,
        quantity: 500,
        unit: MeasurementUnit.gram,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.milk,
        category: MarketCategory.dairy,
        quantity: 1,
        unit: MeasurementUnit.liter,
      ),
      checked: true,
    ),
    (
      item: NewShoppingItem(
        name: samples.stewingBeef,
        category: MarketCategory.meatAndFish,
        quantity: 800,
        unit: MeasurementUnit.gram,
        recipeLink: recipeLink,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.spaghetti,
        category: MarketCategory.grainsAndPasta,
        quantity: 500,
        unit: MeasurementUnit.gram,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.choppedTomatoes,
        category: MarketCategory.cannedGoods,
        quantity: 2,
        unit: MeasurementUnit.can,
        recipeLink: recipeLink,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.paprikaPowder,
        category: MarketCategory.spices,
        quantity: 2,
        unit: MeasurementUnit.tablespoon,
        recipeLink: recipeLink,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.oliveOil,
        category: MarketCategory.vinegarAndOils,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.mineralWater,
        category: MarketCategory.beverages,
        quantity: 6,
        unit: MeasurementUnit.liter,
      ),
      checked: false,
    ),
    (
      item: NewShoppingItem(
        name: samples.dishSoap,
        category: MarketCategory.householdGoods,
      ),
      checked: false,
    ),
  ];
}
