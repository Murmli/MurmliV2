import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/data_types/sync_command_kind.dart';
import '../../../core/sync/data_types/sync_data_type.dart';
import '../../../core/sync/data_types/sync_field_reading.dart';
import '../models/writing/shopping_limits.dart';

const shoppingListScopeKind = 'shoppingList';
const shoppingListNameField = 'name';

/// The root record of a shopping list scope, its id is the id of the scope.
class ShoppingListDataType implements SyncDataType {
  const ShoppingListDataType();

  @override
  String get name => 'shoppingList';

  @override
  String? get rootScopeKind => shoppingListScopeKind;

  @override
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields) {
    if (kind != SyncCommandKind.create &&
        !fields.containsKey(shoppingListNameField)) {
      return;
    }
    final isValid = switch (fields[shoppingListNameField]) {
      final String listName => listName.length <= maxListNameLength,
      _ => false,
    };
    if (!isValid) {
      throw SyncLimitExceededException(
        dataType: name,
        field: shoppingListNameField,
      );
    }
  }

  @override
  Future<void> writeServerRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) async {
    if (recordId != scopeId) {
      throw const FormatException('the id differs from the scope');
    }
    await database
        .into(database.shoppingLists)
        .insertOnConflictUpdate(
          ShoppingListsCompanion.insert(
            id: recordId,
            name: readRequiredField<String>(fields, shoppingListNameField),
          ),
        );
  }

  @override
  Future<void> createRecordIfMissing(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {
    if (recordId != scopeId) {
      return;
    }
    await database
        .into(database.shoppingLists)
        .insert(
          ShoppingListsCompanion.insert(
            id: recordId,
            name: switch (fields[shoppingListNameField]) {
              final String listName => listName,
              _ => '',
            },
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  @override
  Future<void> updateRecordIfPresent(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {
    if (recordId != scopeId) {
      return;
    }
    if (fields[shoppingListNameField] case final String listName) {
      await (database.update(database.shoppingLists)
            ..where((list) => list.id.equals(recordId)))
          .write(ShoppingListsCompanion(name: Value(listName)));
    }
  }

  @override
  Future<void> deleteRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
  }) async {
    if (recordId == scopeId) {
      await deleteScopeRecords(database, scopeId);
    }
  }

  @override
  Future<void> deleteScopeRecords(
    AppDatabase database,
    String scopeId, {
    Set<String> keptRecordIds = const {},
  }) =>
      (database.delete(database.shoppingLists)..where(
            (list) => list.id.equals(scopeId) & list.id.isNotIn(keptRecordIds),
          ))
          .go();

  @override
  Future<void> deleteAllRecords(AppDatabase database) =>
      database.delete(database.shoppingLists).go();

  @override
  Future<String?> scopeLabel(AppDatabase database, String scopeId) async {
    final list = await (database.select(
      database.shoppingLists,
    )..where((list) => list.id.equals(scopeId))).getSingleOrNull();
    return switch (list?.name) {
      final listName? when listName.isNotEmpty => listName,
      _ => null,
    };
  }
}
