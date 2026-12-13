import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../data/items/shopping_item_repository.dart';
import '../../models/items/shopping_item.dart';
import '../../models/items/shopping_item_edit.dart';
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
    ShoppingItem original,
    ShoppingItemEdit edit,
  ) => guardShoppingWrite(() => _repository.updateItem(original, edit));

  Future<ShoppingWriteResult> delete(Iterable<String> itemIds) =>
      guardShoppingWrite(() => _repository.deleteItems(itemIds));

  Future<ShoppingWriteResult> deleteChecked(Iterable<String> itemIds) =>
      guardShoppingWrite(() => _repository.deleteCheckedItems(itemIds));

  Future<ShoppingWriteResult> restore(List<ShoppingItem> items) =>
      guardShoppingWrite(() => _repository.restoreItems(items));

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
