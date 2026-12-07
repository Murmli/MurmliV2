import '../../../../core/sync/sync_core.dart';
import '../../models/lists/shopping_list.dart';
import '../../models/lists/shopping_list_summary.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, ahead of any
/// check of its input and without any change.
abstract interface class ShoppingListRepository {
  Stream<List<ShoppingListSummary>> watchLists();

  Stream<ShoppingList?> watchList(String listId);

  Future<String> createList(String name);

  Future<void> renameList(String listId, String name);

  Future<void> deleteList(String listId);
}
