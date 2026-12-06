import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../data/items/shopping_item_repository.dart';
import '../../models/categories/market_category.dart';
import '../../models/screen/cleanup_preview.dart';
import '../../models/screen/cleanup_scope.dart';
import '../../models/writing/shopping_write_result.dart';
import '../shopping_write_guard.dart';
import 'shopping_item_repository_provider.dart';

part 'shopping_item_actions_provider.g.dart';

class ShoppingItemActions {
  const ShoppingItemActions(this._repository);

  final ShoppingItemRepository _repository;

  Future<ShoppingWriteResult> setChecked(
    String itemId, {
    required bool checked,
  }) => guardShoppingWrite(
    () => _repository.setChecked(itemId, checked: checked),
  );

  Future<ShoppingWriteResult> update(
    String itemId, {
    required String name,
    required double? quantity,
    required String? unitKey,
    required MarketCategory category,
  }) => guardShoppingWrite(
    () => _repository.updateItem(
      itemId,
      name: name,
      quantity: quantity,
      unitKey: unitKey,
      category: category,
    ),
  );

  Future<ShoppingWriteResult> delete(Iterable<String> itemIds) =>
      guardShoppingWrite(() => _repository.deleteItems(itemIds));

  Future<ShoppingWriteResult> confirmCleanup(CleanupPreview preview) =>
      guardShoppingWrite(
        () => switch (preview.scope) {
          CleanupScope.checkedOnly => _repository.deleteCheckedItems(
            preview.itemIds,
          ),
          CleanupScope.all => _repository.deleteItems(preview.itemIds),
        },
      );
}

@Riverpod(keepAlive: true)
ShoppingItemActions shoppingItemActions(Ref ref) =>
    ShoppingItemActions(ref.watch(shoppingItemRepositoryProvider));
