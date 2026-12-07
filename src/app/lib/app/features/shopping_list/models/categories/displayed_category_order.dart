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
  for (final reference in [previous, MarketCategory.values]) {
    for (final (index, category) in reference.indexed) {
      if (!order.contains(category)) {
        order.insert(
          index == 0 ? 0 : order.indexOf(reference[index - 1]) + 1,
          category,
        );
      }
    }
  }
  return order;
}
