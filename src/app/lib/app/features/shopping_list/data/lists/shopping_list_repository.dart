import '../../../../core/sync/sync_core.dart';
import '../../models/lists/shopping_list.dart';
import '../../models/lists/shopping_list_summary.dart';
import '../../models/sharing/members/shopping_list_member.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, ahead of any
/// check of its input and without any change.
abstract interface class ShoppingListRepository {
  Stream<List<ShoppingListSummary>> watchLists();

  Stream<ShoppingList?> watchList(String listId);

  /// The active members, also without a network. Empty until the server has
  /// confirmed a list created on this device.
  Stream<List<ShoppingListMember>> watchMembers(String listId);

  /// The active and the former members by id, to name the person behind a
  /// change.
  Stream<Map<String, ShoppingListMember>> watchPeople(String listId);

  Future<String> createList(String name);

  Future<void> renameList(String listId, String name);

  Future<void> deleteList(String listId);
}
