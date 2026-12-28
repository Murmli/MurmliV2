import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/data_types/sync_command_kind.dart';
import '../../../core/sync/data_types/sync_data_type.dart';
import '../../../core/sync/data_types/sync_field_reading.dart';

const shoppingCategoryOrderCategoriesField = 'categories';

/// The category order of an account, the single record of its personal scope
/// with the id of that scope. Keeps category keys this version does not know,
/// so a reorder sends them back.
class ShoppingCategoryOrderDataType implements SyncDataType {
  const ShoppingCategoryOrderDataType();

  @override
  String get name => 'shoppingCategoryOrder';

  @override
  String? get rootScopeKind => null;

  @override
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields) {
    final isValid = switch (fields[shoppingCategoryOrderCategoriesField]) {
      final List<Object?> keys =>
        keys.every((key) => key is String) &&
            keys.toSet().length == keys.length,
      _ => false,
    };
    if ((kind == SyncCommandKind.create ||
            fields.containsKey(shoppingCategoryOrderCategoriesField)) &&
        !isValid) {
      throw SyncLimitExceededException(
        dataType: name,
        field: shoppingCategoryOrderCategoriesField,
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
    final keys = readRequiredField<List<Object?>>(
      fields,
      shoppingCategoryOrderCategoriesField,
    );
    if (keys.any((key) => key is! String)) {
      throw const FormatException('categories has the wrong type');
    }
    await _upsert(database, scopeId, keys.whereType<String>().toList());
  }

  // A second create of the record acts like setFields at the server.
  @override
  Future<void> createRecordIfMissing(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {
    if (_keysOf(fields) case final keys? when recordId == scopeId) {
      await _upsert(database, scopeId, keys);
    }
  }

  @override
  Future<void> updateRecordIfPresent(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {
    if (_keysOf(fields) case final keys? when recordId == scopeId) {
      await (database.update(database.shoppingCategoryOrders)
            ..where((order) => order.scopeId.equals(scopeId)))
          .write(ShoppingCategoryOrdersCompanion(categories: Value(keys)));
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
      (database.delete(database.shoppingCategoryOrders)..where(
            (order) =>
                order.scopeId.equals(scopeId) &
                order.scopeId.isNotIn(keptRecordIds),
          ))
          .go();

  @override
  Future<void> deleteAllRecords(AppDatabase database) =>
      database.delete(database.shoppingCategoryOrders).go();

  @override
  Future<String?> scopeLabel(AppDatabase database, String scopeId) async =>
      null;

  Future<void> _upsert(
    AppDatabase database,
    String scopeId,
    List<String> categories,
  ) => database
      .into(database.shoppingCategoryOrders)
      .insertOnConflictUpdate(
        ShoppingCategoryOrdersCompanion.insert(
          scopeId: scopeId,
          categories: categories,
        ),
      );
}

List<String>? _keysOf(Map<String, Object?> fields) =>
    switch (fields[shoppingCategoryOrderCategoriesField]) {
      final List<Object?> keys when keys.every((key) => key is String) =>
        keys.whereType<String>().toList(),
      _ => null,
    };
