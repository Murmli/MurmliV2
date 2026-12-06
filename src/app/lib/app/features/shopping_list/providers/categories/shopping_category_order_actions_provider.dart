import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../data/categories/shopping_category_order_repository.dart';
import '../../models/categories/market_category.dart';
import '../../models/writing/shopping_write_result.dart';
import '../shopping_write_guard.dart';
import 'shopping_category_order_repository_provider.dart';

part 'shopping_category_order_actions_provider.g.dart';

class ShoppingCategoryOrderActions {
  const ShoppingCategoryOrderActions(this._repository);

  final ShoppingCategoryOrderRepository _repository;

  Future<ShoppingWriteResult> change(List<MarketCategory> categories) =>
      guardShoppingWrite(() => _repository.setCategoryOrder(categories));

  Future<ShoppingWriteResult> reset() =>
      guardShoppingWrite(_repository.resetCategoryOrder);
}

@Riverpod(keepAlive: true)
ShoppingCategoryOrderActions shoppingCategoryOrderActions(Ref ref) =>
    ShoppingCategoryOrderActions(
      ref.watch(shoppingCategoryOrderRepositoryProvider),
    );
