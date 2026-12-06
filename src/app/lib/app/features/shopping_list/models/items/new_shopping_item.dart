import 'package:dart_mappable/dart_mappable.dart';

import '../categories/market_category.dart';
import 'measurement_unit.dart';
import 'recipe_link.dart';

part 'new_shopping_item.mapper.dart';

@MappableClass()
class NewShoppingItem with NewShoppingItemMappable {
  const NewShoppingItem({
    required this.name,
    required this.category,
    this.quantity,
    this.unit,
    this.recipeLink,
  });

  final String name;
  final MarketCategory category;
  final double? quantity;
  final MeasurementUnit? unit;
  final RecipeLink? recipeLink;
}
