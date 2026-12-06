import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/items/shopping_item.dart';
import 'shopping_item_repository_provider.dart';

part 'shopping_items_provider.g.dart';

@riverpod
Stream<List<ShoppingItem>> shoppingItems(Ref ref, String listId) =>
    ref.watch(shoppingItemRepositoryProvider).watchItems(listId);
