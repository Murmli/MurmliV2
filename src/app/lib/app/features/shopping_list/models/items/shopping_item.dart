import 'package:dart_mappable/dart_mappable.dart';

import '../categories/market_category.dart';
import 'measurement_unit.dart';
import 'recipe_link.dart';

part 'shopping_item.mapper.dart';

@MappableClass()
class ShoppingItem with ShoppingItemMappable {
  const ShoppingItem({
    required this.id,
    required this.listId,
    required this.name,
    required this.quantity,
    required this.unitKey,
    required this.category,
    required this.checked,
    required this.aiPending,
    required this.language,
    required this.createdAt,
    required this.changedAt,
    required this.changedBy,
    required this.recipeLink,
  });

  final String id;
  final String listId;
  final String name;
  final double? quantity;

  /// The unit key exactly as stored, also one this version does not know, so
  /// an edit that leaves the unit alone can hand it back unchanged.
  final String? unitKey;
  final MarketCategory category;
  final bool checked;

  /// Whether the server still waits for the AI to refine the item. Only the
  /// server sets and clears it.
  final bool aiPending;
  final String language;
  final DateTime createdAt;
  final DateTime changedAt;
  final String? changedBy;
  final RecipeLink? recipeLink;

  /// `null` for no unit and for a key this version does not know.
  MeasurementUnit? get unit {
    final key = unitKey;
    return key == null ? null : MeasurementUnit.fromKey(key);
  }
}
