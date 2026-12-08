import 'package:dart_mappable/dart_mappable.dart';

import '../categories/market_category.dart';

part 'shopping_item_edit.mapper.dart';

@MappableClass()
class ShoppingItemEdit with ShoppingItemEditMappable {
  const ShoppingItemEdit({
    required this.name,
    required this.quantity,
    required this.unitKey,
    required this.category,
  });

  final String name;
  final double? quantity;
  final String? unitKey;
  final MarketCategory category;
}
