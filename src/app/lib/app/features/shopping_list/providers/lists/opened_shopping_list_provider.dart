import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../core/storage/preference_keys.dart';
import '../../../../core/storage/shared_preferences_provider.dart';
import '../../../../core/sync/sync_core.dart';
import '../../models/lists/list_neighbor.dart';
import '../../models/lists/opened_shopping_list_state.dart';
import '../../models/lists/shopping_list_summary.dart';
import '../../models/lists/vanished_shopping_list.dart';
import '../../models/writing/shopping_write_result.dart';
import '../shopping_write_guard.dart';
import 'ready_shopping_lists_provider.dart';
import 'shopping_list_opened_times_provider.dart';
import 'shopping_list_repository_provider.dart';

part 'opened_shopping_list_provider.g.dart';

@Riverpod(keepAlive: true)
class OpenedShoppingList extends _$OpenedShoppingList {
  final _ownDeletedListIds = <String>{};
  List<ShoppingListSummary>? _lastLists;
  String? _previousAccountId;
  var _ignoringListsUntilNotReady = false;

  /// The list to open as soon as it is on the device.
  String? _awaitedListId;

  @override
  OpenedShoppingListState build() {
    final accountId = ref.watch(
      signedInAccountProvider.select((account) => account?.id),
    );
    final lists = ref.read(readyShoppingListsProvider);
    final switchedAccount =
        _previousAccountId != null && accountId != _previousAccountId;
    _previousAccountId = accountId;
    _ownDeletedListIds.clear();
    _awaitedListId = null;
    ref.listen(readyShoppingListsProvider, (_, lists) => _onLists(lists));
    // The wipe of the previous account reaches the list stream and the first
    // sync flag in no fixed order, so lists read before the flag turns false
    // still belong to the previous account.
    _ignoringListsUntilNotReady = switchedAccount && lists != null;
    if (_ignoringListsUntilNotReady) {
      _lastLists = null;
      return const OpenedShoppingListState();
    }
    _lastLists = lists;
    return OpenedShoppingListState(listId: _startListId(lists));
  }

  void open(String listId) {
    final lists = _lastLists;
    if (lists == null || !lists.any((list) => list.id == listId)) {
      return;
    }
    _awaitedListId = null;
    if (state.listId != listId || state.notice != null) {
      _select(listId);
    }
  }

  /// Opens the list now or once a sync round has brought it, unless another
  /// list is opened or created before.
  void openWhenAvailable(String listId) {
    _awaitedListId = listId;
    open(listId);
  }

  /// Also deletes the stored notice of the removed list.
  void markNoticeShown() {
    final notice = state.notice;
    if (notice == null || notice.isShown) {
      return;
    }
    state = state.copyWith(notice: notice.copyWith(isShown: true));
    unawaited(
      ref.read(syncCoreProvider).dismissRemovedScopeNotice(notice.listId),
    );
  }

  void acknowledgeNotice() {
    state = OpenedShoppingListState(listId: state.listId);
  }

  Future<ShoppingWriteResult> createList(String name) async {
    late String listId;
    final result = await guardShoppingWrite(() async {
      listId = await ref.read(shoppingListRepositoryProvider).createList(name);
    });
    if (result is ShoppingWritten && ref.mounted) {
      _awaitedListId = null;
      _select(listId);
    }
    return result;
  }

  Future<ShoppingWriteResult> deleteList(String listId) async {
    if (listId == state.listId) {
      _ownDeletedListIds.add(listId);
    }
    final listsBeforeDeletion = _lastLists ?? const [];
    try {
      final result = await guardShoppingWrite(
        () => ref.read(shoppingListRepositoryProvider).deleteList(listId),
      );
      if (result is ShoppingWritten && ref.mounted && state.listId == listId) {
        _select(neighborListId(listsBeforeDeletion, listId));
      }
      return result;
    } finally {
      _ownDeletedListIds.remove(listId);
    }
  }

  void _onLists(List<ShoppingListSummary>? lists) {
    if (_ignoringListsUntilNotReady) {
      if (lists != null) {
        return;
      }
      _ignoringListsUntilNotReady = false;
    }
    final previousLists = _lastLists;
    _lastLists = lists;
    if (lists == null) {
      state = const OpenedShoppingListState();
      return;
    }
    final awaitedListId = _awaitedListId;
    if (awaitedListId != null &&
        lists.any((list) => list.id == awaitedListId)) {
      open(awaitedListId);
      return;
    }
    final openedListId = state.listId;
    if (openedListId == null) {
      final listId = _startListId(lists);
      if (listId != null) {
        state = OpenedShoppingListState(listId: listId, notice: state.notice);
        _recordOpened(listId);
      }
    } else if (previousLists != null &&
        !lists.any((list) => list.id == openedListId)) {
      _onOpenedListMissing(previousLists, lists, openedListId);
    }
  }

  void _onOpenedListMissing(
    List<ShoppingListSummary> previousLists,
    List<ShoppingListSummary> lists,
    String openedListId,
  ) {
    final vanishedList = previousLists
        .where((list) => list.id == openedListId)
        .firstOrNull;
    if (vanishedList == null) {
      return;
    }
    final remainingListIds = {for (final list in lists) list.id};
    final neighborId = neighborListId([
      for (final list in previousLists)
        if (list.id == openedListId || remainingListIds.contains(list.id)) list,
    ], openedListId);
    final isOwnRemoval =
        _ownDeletedListIds.remove(openedListId) ||
        ref.read(syncCoreProvider).wasRemovedByOwnAccount(openedListId);
    _select(
      neighborId,
      notice: isOwnRemoval
          ? null
          : VanishedShoppingList(
              listId: openedListId,
              listName: vanishedList.name,
            ),
    );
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

  void _select(String? listId, {VanishedShoppingList? notice}) {
    state = OpenedShoppingListState(listId: listId, notice: notice);
    if (listId != null) {
      unawaited(
        ref
            .read(sharedPreferencesProvider)
            .setString(PreferenceKeys.lastOpenedShoppingListId, listId),
      );
      _recordOpened(listId);
    }
  }

  void _recordOpened(String listId) => unawaited(
    ref
        .read(shoppingListOpenedTimesProvider.notifier)
        .record(listId, _lastLists?.map((list) => list.id) ?? const <String>[]),
  );
}
