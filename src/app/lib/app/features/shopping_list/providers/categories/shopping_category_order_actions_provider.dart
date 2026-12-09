import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../data/categories/shopping_category_order_repository.dart';
import '../../models/categories/market_category.dart';
import '../../models/writing/shopping_write_result.dart';
import '../shopping_write_guard.dart';
import 'shopping_category_order_repository_provider.dart';

part 'shopping_category_order_actions_provider.g.dart';

class ShoppingCategoryOrderActions {
  ShoppingCategoryOrderActions(this._repository);

  final ShoppingCategoryOrderRepository _repository;
  Future<void> _operations = Future.value();

  Future<ShoppingWriteResult> change(List<MarketCategory> categories) =>
      _enqueue(
        () =>
            guardShoppingWrite(() => _repository.setCategoryOrder(categories)),
      );

  Future<ShoppingWriteResult> reset() =>
      _enqueue(() => guardShoppingWrite(_repository.resetCategoryOrder));

  Future<ShoppingWriteResult> _enqueue(
    Future<ShoppingWriteResult> Function() step,
  ) {
    final result = _operations.then((_) => step());
    _operations = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}

@Riverpod(keepAlive: true)
ShoppingCategoryOrderActions shoppingCategoryOrderActions(Ref ref) =>
    ShoppingCategoryOrderActions(
      ref.watch(shoppingCategoryOrderRepositoryProvider),
    );
