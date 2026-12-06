import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/storage/preference_keys.dart';
import '../../../core/storage/shared_preferences_provider.dart';
import '../models/opened_shopping_list_state.dart';
import '../models/shopping_list_summary.dart';
import '../models/shopping_write_result.dart';
import 'ready_shopping_lists_provider.dart';
import 'shopping_list_repository_provider.dart';
import 'shopping_write_guard.dart';

part 'opened_shopping_list_provider.g.dart';

@Riverpod(keepAlive: true)
class OpenedShoppingList extends _$OpenedShoppingList {
  @override
  OpenedShoppingListState build() {
    ref.listen(readyShoppingListsProvider, (_, lists) => _onLists(lists));
    return OpenedShoppingListState(
      listId: _startListId(ref.read(readyShoppingListsProvider)),
    );
  }

  void open(String listId) {
    if (state.listId != listId) {
      _select(listId);
    }
  }

  Future<ShoppingWriteResult> createList(String name) async {
    late String listId;
    final result = await guardShoppingWrite(() async {
      listId = await ref.read(shoppingListRepositoryProvider).createList(name);
    });
    if (result is ShoppingWritten && ref.mounted) {
      _select(listId);
    }
    return result;
  }

  void _onLists(List<ShoppingListSummary>? lists) {
    if (lists == null) {
      state = const OpenedShoppingListState();
    } else if (state.listId == null) {
      final listId = _startListId(lists);
      if (listId != null) {
        state = OpenedShoppingListState(listId: listId);
      }
    }
  }

  String? _startListId(List<ShoppingListSummary>? lists) {
    if (lists == null || lists.isEmpty) {
      return null;
    }
    final rememberedListId = ref
        .read(sharedPreferencesProvider)
        .getString(PreferenceKeys.lastOpenedShoppingListId);
    return lists.any((list) => list.id == rememberedListId)
        ? rememberedListId
        : lists.first.id;
  }

  void _select(String listId) {
    state = OpenedShoppingListState(listId: listId);
    unawaited(
      ref
          .read(sharedPreferencesProvider)
          .setString(PreferenceKeys.lastOpenedShoppingListId, listId),
    );
  }
}
