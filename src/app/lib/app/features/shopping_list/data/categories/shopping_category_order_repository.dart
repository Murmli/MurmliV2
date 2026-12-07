import '../../../../core/sync/sync_core.dart';
import '../../models/categories/market_category.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../shopping_list_exceptions.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, ahead of any
/// check of its input and without any change.
abstract interface class ShoppingCategoryOrderRepository {
  /// The 22 categories in the order of the account, the default order while
  /// no order is stored.
  Stream<List<MarketCategory>> watchCategoryOrder();

  /// Sends the whole order and keeps the keys this version does not know at
  /// their place. Does nothing when [categories] equals the order shown now.
  /// Throws [ShoppingListLimitExceededException] with
  /// [ShoppingListLimit.invalidValue] unless [categories] names each of the 22
  /// categories exactly once.
  Future<void> setCategoryOrder(List<MarketCategory> categories);

  /// Stores an explicitly empty order, which reads as the default order.
  /// Does nothing when no order is stored or the stored one is empty.
  Future<void> resetCategoryOrder();
}
