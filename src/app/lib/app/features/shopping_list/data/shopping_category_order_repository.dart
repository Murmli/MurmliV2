import '../models/market_category.dart';

abstract interface class ShoppingCategoryOrderRepository {
  /// The 22 categories in the order of the account, the default order while
  /// no order is stored.
  Stream<List<MarketCategory>> watchCategoryOrder();
}
