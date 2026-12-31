import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/recipe_link.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_section_rows.dart';

const sampleEntryText = '2 Liter Milch';

const sampleRawText = 'Bananen, Brot und Tomaten';

const sampleLongName =
    'Haferflocken kernig aus ökologischem Anbau, glutenfrei und ungesüßt';

final ShoppingItemRowActions inertItemActions = (
  onToggleChecked: (_) {},
  onOpenMenu: (_) {},
  onEdit: (_) {},
  onDelete: (_) => Future.value(false),
);

ShoppingItem sampleShoppingItem({
  required String id,
  required String name,
  MarketCategory category = MarketCategory.miscellaneous,
  double? quantity,
  String? unitKey,
  bool checked = false,
  bool aiPending = false,
  RecipeLink? recipeLink,
  int minute = 0,
}) {
  final changedAt = DateTime.utc(2026, 1, 1).add(Duration(minutes: minute));
  return ShoppingItem(
    id: id,
    listId: 'sample-list',
    name: name,
    quantity: quantity,
    unitKey: unitKey,
    category: category,
    checked: checked,
    aiPending: aiPending,
    language: 'de',
    createdAt: DateTime.utc(2026),
    changedAt: changedAt,
    changedBy: null,
    recipeLink: recipeLink,
  );
}

final rawSampleItem = sampleShoppingItem(
  id: 'sample-raw',
  name: sampleRawText,
  aiPending: true,
);

final openSampleItem = sampleShoppingItem(
  id: 'sample-open',
  name: 'Hafermilch',
  category: MarketCategory.beverages,
  quantity: 2,
  unitKey: 'liter',
);

final recipeSampleItem = sampleShoppingItem(
  id: 'sample-recipe',
  name: 'Rote Linsen',
  category: MarketCategory.grainsAndPasta,
  quantity: 250,
  unitKey: 'gram',
  recipeLink: const RecipeLink(
    recipeId: 'sample-recipe-link',
    recipeName: 'Linsensuppe mit Kokosmilch',
  ),
);

final quantityFormatSamples = [
  sampleShoppingItem(
    id: 'sample-liter',
    name: 'Orangensaft',
    category: MarketCategory.beverages,
    quantity: 1.5,
    unitKey: 'liter',
  ),
  sampleShoppingItem(
    id: 'sample-number-only',
    name: 'Zitronen',
    category: MarketCategory.fruits,
    quantity: 2,
  ),
  sampleShoppingItem(
    id: 'sample-kilogram',
    name: 'Paprikapulver',
    category: MarketCategory.spices,
    quantity: 0.125,
    unitKey: 'kilogram',
  ),
  sampleShoppingItem(
    id: 'sample-unit-only',
    name: 'Küchenrolle',
    category: MarketCategory.householdGoods,
    unitKey: 'piece',
  ),
  sampleShoppingItem(
    id: 'sample-plain-number',
    name: 'Avocados',
    category: MarketCategory.vegetables,
    quantity: 3,
  ),
  sampleShoppingItem(
    id: 'sample-unknown-unit',
    name: 'Petersilie',
    category: MarketCategory.vegetables,
    quantity: 3,
    unitKey: 'bunch',
  ),
];

final longNameSampleItem = sampleShoppingItem(
  id: 'sample-long',
  name: sampleLongName,
  category: MarketCategory.cerealsAndMuesli,
  quantity: 500,
  unitKey: 'gram',
);

final checkedSampleItem = sampleShoppingItem(
  id: 'sample-checked',
  name: 'Vollkornbrot',
  category: MarketCategory.bakery,
  quantity: 1,
  unitKey: 'piece',
  checked: true,
);

final vegetableSectionSamples = [
  sampleShoppingItem(
    id: 'section-carrots',
    name: 'Karotten',
    category: MarketCategory.vegetables,
    quantity: 500,
    unitKey: 'gram',
  ),
  sampleShoppingItem(
    id: 'section-zucchini',
    name: 'Zucchini',
    category: MarketCategory.vegetables,
    quantity: 2,
    recipeLink: const RecipeLink(
      recipeId: 'section-recipe',
      recipeName: 'Gemüsepfanne mit Reis',
    ),
  ),
  sampleShoppingItem(
    id: 'section-spinach',
    name: 'Blattspinat',
    category: MarketCategory.vegetables,
    quantity: 1,
    unitKey: 'bunch',
  ),
];

final checkedSectionSamples = [
  sampleShoppingItem(
    id: 'section-checked-bread',
    name: 'Vollkornbrot',
    category: MarketCategory.bakery,
    quantity: 1,
    unitKey: 'piece',
    checked: true,
    minute: 1,
  ),
  sampleShoppingItem(
    id: 'section-checked-yoghurt',
    name: 'Naturjoghurt',
    category: MarketCategory.dairy,
    quantity: 500,
    unitKey: 'gram',
    checked: true,
    minute: 2,
  ),
  sampleShoppingItem(
    id: 'section-checked-apples',
    name: 'Äpfel',
    category: MarketCategory.fruits,
    quantity: 6,
    checked: true,
    minute: 3,
  ),
];
