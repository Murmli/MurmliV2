import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/sync/sync_core.dart';
import '../models/shopping_list_summary.dart';
import 'shopping_lists_provider.dart';

part 'ready_shopping_lists_provider.g.dart';

@riverpod
List<ShoppingListSummary>? readyShoppingLists(Ref ref) {
  if (!(ref.watch(firstSyncCompletedProvider).value ?? false)) {
    return null;
  }
  return ref.watch(shoppingListsProvider).value;
}
