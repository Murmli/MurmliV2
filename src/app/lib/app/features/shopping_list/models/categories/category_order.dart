import 'market_category.dart';

/// A category the stored keys do not name goes directly after the category
/// that precedes it in the default order, the first category to the front.
List<MarketCategory> resolveCategoryOrder(List<String> storedKeys) {
  final order = {for (final key in storedKeys) ?MarketCategory.fromKey(key)}
      .toList();
  insertMissingCategories(order, MarketCategory.values);
  return order;
}

void insertMissingCategories(
  List<MarketCategory> order,
  List<MarketCategory> reference,
) {
  for (final (index, category) in reference.indexed) {
    if (!order.contains(category)) {
      order.insert(
        index == 0 ? 0 : order.indexOf(reference[index - 1]) + 1,
        category,
      );
    }
  }
}

/// Keys this version does not know go back directly after the key they
/// followed in the stored order, to the front without a predecessor, so they
/// survive a reorder.
List<String> categoryKeysForStorage(
  List<MarketCategory> categories,
  List<String> storedKeys,
) {
  final keys = [for (final category in categories) category.key];
  String? previousKey;
  for (final key in storedKeys) {
    if (MarketCategory.fromKey(key) == null && !keys.contains(key)) {
      keys.insert(previousKey == null ? 0 : keys.indexOf(previousKey) + 1, key);
    }
    previousKey = key;
  }
  return keys;
}
