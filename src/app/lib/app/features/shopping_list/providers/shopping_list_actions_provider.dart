import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/shopping_list_repository.dart';
import '../models/shopping_write_result.dart';
import 'shopping_list_repository_provider.dart';
import 'shopping_write_guard.dart';

part 'shopping_list_actions_provider.g.dart';

class ShoppingListActions {
  const ShoppingListActions(this._repository);

  final ShoppingListRepository _repository;

  Future<ShoppingWriteResult> rename(String listId, String name) =>
      guardShoppingWrite(() => _repository.renameList(listId, name));
}

@Riverpod(keepAlive: true)
ShoppingListActions shoppingListActions(Ref ref) =>
    ShoppingListActions(ref.watch(shoppingListRepositoryProvider));
