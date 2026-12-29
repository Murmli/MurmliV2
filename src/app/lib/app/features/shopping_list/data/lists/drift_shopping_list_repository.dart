import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show mapEquals;

import '../../../../core/database/app_database.dart';
import '../../../../core/identifiers/new_uuid.dart';
import '../../../../core/sync/protocol/sync_response.dart';
import '../../../../core/sync/sync_core.dart';
import '../../models/lists/list_name_order.dart';
import '../../models/lists/shopping_list.dart';
import '../../models/lists/shopping_list_summary.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../../sync/shopping_list_data_type.dart';
import '../shopping_list_exceptions.dart';
import 'shopping_list_repository.dart';

const _ownerRole = 'owner';

class DriftShoppingListRepository implements ShoppingListRepository {
  DriftShoppingListRepository(this._database, this._syncCore);

  final AppDatabase _database;
  final SyncCore _syncCore;

  static const _listType = ShoppingListDataType();

  $ShoppingListsTable get _lists => _database.shoppingLists;
  $ShoppingListItemsTable get _items => _database.shoppingListItems;

  // A list created on this device has no member entry until the server
  // confirms it, and counts as owned.
  Expression<bool> _isOwnedList(Expression<String> listId) => notExistsQuery(
    _database.select(_database.syncMembers)..where(
      (member) =>
          member.scopeId.equalsExp(listId) &
          member.isOwn &
          member.role.equals(_ownerRole).not(),
    ),
  );

  Expression<bool> _isSharedList(Expression<String> listId) => existsQuery(
    _database.select(_database.syncMembers)..where(
      (member) =>
          member.scopeId.equalsExp(listId) &
          member.isOwn.not() &
          member.state.equals(SyncMemberState.active.name),
    ),
  );

  @override
  Stream<List<ShoppingListSummary>> watchLists() {
    final openItemCount = _items.id.count(filter: _items.checked.not());
    final itemCount = _items.id.count();
    final isOwned = _isOwnedList(_lists.id);
    final isShared = _isSharedList(_lists.id);
    final query =
        _database.select(_lists).join([
            leftOuterJoin(
              _items,
              _items.scopeId.equalsExp(_lists.id),
              useColumns: false,
            ),
          ])
          ..addColumns([openItemCount, itemCount, isOwned, isShared])
          ..groupBy([_lists.id]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          ShoppingListSummary(
            id: row.readTable(_lists).id,
            name: row.readTable(_lists).name,
            openItemCount: row.read(openItemCount)!,
            itemCount: row.read(itemCount)!,
            isOwned: row.read(isOwned)!,
            isShared: row.read(isShared)!,
          ),
      ]..sort(compareListNames),
    );
  }

  @override
  Stream<ShoppingList?> watchList(String listId) =>
      (_database.select(
        _lists,
      )..where((list) => list.id.equals(listId))).watchSingleOrNull().map(
        (row) => row == null ? null : ShoppingList(id: row.id, name: row.name),
      );

  @override
  Stream<List<ShoppingListMember>> watchMembers(String listId) =>
      _syncCore.watchMembers(listId).map((members) {
        final people = _peopleOf(members);
        return [
          for (final member in members)
            if (member.state == SyncMemberState.active.name)
              people[member.memberId]!,
        ];
      });

  @override
  Stream<Map<String, ShoppingListMember>> watchPeople(String listId) =>
      _syncCore.watchMembers(listId).map(_peopleOf).distinct(mapEquals);

  static Map<String, ShoppingListMember> _peopleOf(List<SyncMember> members) {
    // Former members count too, so a person who leaves does not change the
    // colors of the others.
    final otherIds = [
      for (final member in members)
        if (!member.isOwn) member.memberId,
    ];
    return {
      for (final member in members)
        member.memberId: ShoppingListMember(
          id: member.memberId,
          name: member.name,
          isOwner: member.role == _ownerRole,
          isOwn: member.isOwn,
          isOwnershipOffered: member.ownershipOffered,
          colorIndex: member.isOwn ? null : otherIds.indexOf(member.memberId),
        ),
    };
  }

  Future<bool?> _readOwnership(String listId) {
    final isOwned = _isOwnedList(_lists.id);
    return (_database.selectOnly(_lists)
          ..addColumns([isOwned])
          ..where(_lists.id.equals(listId)))
        .map((row) => row.read(isOwned)!)
        .getSingleOrNull();
  }

  Future<int> _countOwnLists() {
    final count = _lists.id.count();
    return (_database.selectOnly(_lists)
          ..addColumns([count])
          ..where(_isOwnedList(_lists.id)))
        .map((row) => row.read(count)!)
        .getSingle();
  }

  static void _requireValidListName(String trimmedName) {
    if (!isValidListName(trimmedName)) {
      throw ShoppingListLimitExceededException(
        trimmedName.isEmpty
            ? ShoppingListLimit.listNameEmpty
            : ShoppingListLimit.listNameTooLong,
      );
    }
  }

  @override
  Future<String> createList(String name) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      final trimmedName = trimName(name);
      _requireValidListName(trimmedName);
      if (await _countOwnLists() >= maxOwnListsPerAccount) {
        throw const ShoppingListLimitExceededException(
          ShoppingListLimit.listsPerAccount,
        );
      }
      final listId = newUuid();
      await transaction.create(
        dataType: _listType,
        scopeId: listId,
        recordId: listId,
        fields: {shoppingListNameField: trimmedName},
      );
      return listId;
    }),
  );

  @override
  Future<void> renameList(String listId, String name) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      final trimmedName = trimName(name);
      _requireValidListName(trimmedName);
      final stored = await (_database.select(
        _lists,
      )..where((list) => list.id.equals(listId))).getSingleOrNull();
      if (stored == null || stored.name == trimmedName) {
        return;
      }
      await transaction.setFields(
        dataType: _listType,
        scopeId: listId,
        recordId: listId,
        fields: {shoppingListNameField: trimmedName},
      );
    }),
  );

  @override
  Future<void> deleteList(String listId) => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      switch (await _readOwnership(listId)) {
        case null:
          return;
        case false:
          throw const ShoppingListNotOwnedException();
        case true:
          await transaction.delete(
            dataType: _listType,
            scopeId: listId,
            recordId: listId,
          );
      }
    }),
  );
}
