import 'category_order.dart';
import 'market_category.dart';

/// The visible categories in the given order; every other category stays
/// directly after the category that preceded it in [previous], so a section
/// that hides animates out where it stood. Categories [previous] does not
/// name follow the same rule over the default order.
List<MarketCategory> displayedCategoryOrder({
  required List<MarketCategory> previous,
  required List<MarketCategory> visible,
}) {
  final order = List.of(visible);
  insertMissingCategories(order, previous);
  insertMissingCategories(order, MarketCategory.values);
  return order;
}
