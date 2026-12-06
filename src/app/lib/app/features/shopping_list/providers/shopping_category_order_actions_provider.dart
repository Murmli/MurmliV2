import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/shopping_category_order_repository.dart';
import '../models/market_category.dart';
import '../models/shopping_write_result.dart';
import 'shopping_category_order_repository_provider.dart';
import 'shopping_write_guard.dart';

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
