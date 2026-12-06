import 'package:dart_mappable/dart_mappable.dart';

import '../items/shopping_item.dart';
import 'market_category.dart';

part 'shopping_category_group.mapper.dart';

@MappableClass()
class ShoppingCategoryGroup with ShoppingCategoryGroupMappable {
  const ShoppingCategoryGroup({required this.category, required this.items});

  final MarketCategory category;

  /// Exactly the open items of [category], so the length is the per-category
  /// count shown next to the category.
  final List<ShoppingItem> items;
}
