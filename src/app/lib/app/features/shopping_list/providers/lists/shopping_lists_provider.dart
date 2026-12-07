import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/lists/shopping_list_summary.dart';
import 'shopping_list_repository_provider.dart';

part 'shopping_lists_provider.g.dart';

@riverpod
Stream<List<ShoppingListSummary>> shoppingLists(Ref ref) =>
    ref.watch(shoppingListRepositoryProvider).watchLists();
