import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/storage/preference_keys.dart';
import '../../../core/storage/shared_preferences_provider.dart';
import '../models/shopping_list_summary.dart';
import 'shopping_list_repository.dart';

part 'opened_shopping_list_provider.g.dart';

@riverpod
Stream<List<ShoppingListSummary>> shoppingLists(Ref ref) =>
    ref.watch(shoppingListRepositoryProvider).watchLists();

/// The list the user opened last, stored on the device. It may no longer
/// exist, [currentShoppingListIdProvider] falls back for that.
@Riverpod(keepAlive: true)
class LastOpenedShoppingListId extends _$LastOpenedShoppingListId {
  @override
  String? build() => ref
      .watch(sharedPreferencesProvider)
      .getString(PreferenceKeys.lastOpenedShoppingListId);

  Future<void> open(String listId) async {
    await ref
        .read(sharedPreferencesProvider)
        .setString(PreferenceKeys.lastOpenedShoppingListId, listId);
    state = listId;
  }
}

/// The list the tab shows, `null` while the lists load or without any list.
@riverpod
String? currentShoppingListId(Ref ref) {
  final lists = ref.watch(shoppingListsProvider).value;
  return lists == null
      ? null
      : openedShoppingListIdOf(
          lists,
          ref.watch(lastOpenedShoppingListIdProvider),
        );
}

/// The last opened list while it exists, otherwise the first by name.
String? openedShoppingListIdOf(
  List<ShoppingListSummary> lists,
  String? lastOpenedListId,
) => lists.any((list) => list.id == lastOpenedListId)
    ? lastOpenedListId
    : lists.firstOrNull?.id;
