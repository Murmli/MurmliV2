import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/recipe_link.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';

import 'sample_items.dart';

const singleSampleList = [
  ShoppingListSummary(
    id: 'sample-list',
    name: 'Wocheneinkauf',
    openItemCount: 0,
    itemCount: 0,
    isOwned: true,
    isShared: false,
  ),
];

final filledSampleItems = [
  sampleShoppingItem(
    id: 'filled-carrots',
    name: 'Karotten',
    category: MarketCategory.vegetables,
    quantity: 500,
    unitKey: 'gram',
  ),
  sampleShoppingItem(
    id: 'filled-zucchini',
    name: 'Zucchini',
    category: MarketCategory.vegetables,
    quantity: 2,
    recipeLink: const RecipeLink(
      recipeId: 'filled-recipe-vegetables',
      recipeName: 'Gemüsepfanne mit Reis',
    ),
  ),
  sampleShoppingItem(
    id: 'filled-spinach',
    name: 'Blattspinat',
    category: MarketCategory.vegetables,
    quantity: 1,
    unitKey: 'bunch',
  ),
  sampleShoppingItem(
    id: 'filled-apples',
    name: 'Äpfel',
    category: MarketCategory.fruits,
    quantity: 6,
  ),
  sampleShoppingItem(
    id: 'filled-lemons',
    name: 'Zitronen',
    category: MarketCategory.fruits,
    quantity: 3,
  ),
  sampleShoppingItem(
    id: 'filled-rolls',
    name: 'Dinkelbrötchen',
    category: MarketCategory.bakery,
    quantity: 4,
    unitKey: 'piece',
  ),
  sampleShoppingItem(
    id: 'filled-sourdough',
    name: 'Sauerteigbrot',
    category: MarketCategory.bakery,
    quantity: 1,
    unitKey: 'piece',
  ),
  sampleShoppingItem(
    id: 'filled-yoghurt',
    name: 'Naturjoghurt',
    category: MarketCategory.dairy,
    quantity: 500,
    unitKey: 'gram',
  ),
  sampleShoppingItem(
    id: 'filled-butter',
    name: 'Butter',
    category: MarketCategory.dairy,
    quantity: 250,
    unitKey: 'gram',
  ),
  sampleShoppingItem(
    id: 'filled-lentils',
    name: 'Rote Linsen',
    category: MarketCategory.grainsAndPasta,
    quantity: 250,
    unitKey: 'gram',
    recipeLink: const RecipeLink(
      recipeId: 'filled-recipe-lentils',
      recipeName: 'Linsensuppe mit Kokosmilch',
    ),
  ),
  sampleShoppingItem(
    id: 'filled-pasta',
    name: 'Vollkornnudeln',
    category: MarketCategory.grainsAndPasta,
    quantity: 500,
    unitKey: 'gram',
  ),
  sampleShoppingItem(
    id: 'filled-paprika',
    name: 'Paprikapulver',
    category: MarketCategory.spices,
    quantity: 50,
    unitKey: 'gram',
  ),
  sampleShoppingItem(
    id: 'filled-cinnamon',
    name: 'Zimt',
    category: MarketCategory.spices,
    quantity: 1,
  ),
  sampleShoppingItem(
    id: 'filled-oat-drink',
    name: 'Hafermilch',
    category: MarketCategory.beverages,
    quantity: 2,
    unitKey: 'liter',
  ),
  sampleShoppingItem(
    id: 'filled-juice',
    name: 'Orangensaft',
    category: MarketCategory.beverages,
    quantity: 1.5,
    unitKey: 'liter',
  ),
  sampleShoppingItem(
    id: 'filled-kitchen-roll',
    name: 'Küchenrolle',
    category: MarketCategory.householdGoods,
    quantity: 1,
    unitKey: 'piece',
  ),
  sampleShoppingItem(
    id: 'filled-sponges',
    name: 'Spülschwämme',
    category: MarketCategory.householdGoods,
    quantity: 3,
  ),
  sampleShoppingItem(
    id: 'filled-checked-bread',
    name: 'Vollkornbrot',
    category: MarketCategory.bakery,
    quantity: 1,
    unitKey: 'piece',
    checked: true,
    minute: 1,
  ),
  sampleShoppingItem(
    id: 'filled-checked-cheese',
    name: 'Bergkäse',
    category: MarketCategory.dairy,
    quantity: 200,
    unitKey: 'gram',
    checked: true,
    minute: 2,
  ),
  sampleShoppingItem(
    id: 'filled-checked-bananas',
    name: 'Bananen',
    category: MarketCategory.fruits,
    quantity: 5,
    checked: true,
    minute: 3,
  ),
];

final allCheckedSampleItems = [
  sampleShoppingItem(
    id: 'all-checked-bread',
    name: 'Vollkornbrot',
    category: MarketCategory.bakery,
    quantity: 1,
    unitKey: 'piece',
    checked: true,
    minute: 1,
  ),
  sampleShoppingItem(
    id: 'all-checked-yoghurt',
    name: 'Naturjoghurt',
    category: MarketCategory.dairy,
    quantity: 500,
    unitKey: 'gram',
    checked: true,
    minute: 2,
  ),
  sampleShoppingItem(
    id: 'all-checked-apples',
    name: 'Äpfel',
    category: MarketCategory.fruits,
    quantity: 6,
    checked: true,
    minute: 3,
  ),
  sampleShoppingItem(
    id: 'all-checked-oat-drink',
    name: 'Hafermilch',
    category: MarketCategory.beverages,
    quantity: 2,
    unitKey: 'liter',
    checked: true,
    minute: 4,
  ),
];

const _manyWords = [
  'Karotten',
  'Haferflocken',
  'Birnen',
  'Linsen',
  'Basilikum',
  'Joghurt',
  'Mandeln',
  'Reis',
  'Tomaten',
  'Kichererbsen',
];

List<ShoppingItem> manySampleItems(int count) => [
  for (var index = 0; index < count; index++)
    sampleShoppingItem(
      id: 'many-$index',
      name: '${_manyWords[index % _manyWords.length]} ${index + 1}',
      category: MarketCategory.values[index % MarketCategory.values.length],
      quantity: index % 5 == 0 ? (index % 9 + 1).toDouble() : null,
      checked: index % 7 == 0,
      minute: index,
    ),
];
