import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/data_types/sync_command_kind.dart';
import '../../../core/sync/data_types/sync_data_type.dart';
import '../../../core/sync/data_types/sync_field_reading.dart';
import '../models/categories/market_category.dart';
import 'shopping_list_item_fields.dart';

/// An item of a shopping list. Category and unit keep keys this version does
/// not know, so they survive until a newer version can show them.
class ShoppingListItemDataType implements SyncDataType {
  const ShoppingListItemDataType();

  @override
  String get name => 'shoppingListItem';

  @override
  String? get rootScopeKind => null;

  @override
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields) =>
      checkShoppingListItemLimits(dataType: name, kind: kind, fields: fields);

  @override
  Future<void> writeServerRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) async {
    await database
        .into(database.shoppingListItems)
        .insertOnConflictUpdate(
          ShoppingListItemsCompanion.insert(
            id: recordId,
            scopeId: scopeId,
            name: readRequiredField<String>(fields, shoppingListItemNameField),
            quantity: Value(
              readOptionalField<num>(
                fields,
                shoppingListItemQuantityField,
              )?.toDouble(),
            ),
            unit: Value(
              readOptionalField<String>(fields, shoppingListItemUnitField),
            ),
            category: readRequiredField<String>(
              fields,
              shoppingListItemCategoryField,
            ),
            checked: Value(
              readOptionalField<bool>(fields, shoppingListItemCheckedField) ??
                  false,
            ),
            // An absent value would keep the stored one on conflict.
            aiPending: Value(
              readOptionalField<bool>(fields, shoppingListItemAiPendingField) ??
                  false,
            ),
            language: readRequiredField<String>(
              fields,
              shoppingListItemLanguageField,
            ),
            createdAt: readRequiredField<int>(
              fields,
              shoppingListItemCreatedAtField,
            ),
            changedAt: readRequiredField<int>(
              fields,
              shoppingListItemChangedAtField,
            ),
            changedBy: Value(
              readOptionalField<String>(fields, shoppingListItemChangedByField),
            ),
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
    final ownMemberId = await _ownMemberId(database, scopeId);
    await database
        .into(database.shoppingListItems)
        .insert(
          ShoppingListItemsCompanion.insert(
            id: recordId,
            scopeId: scopeId,
            name:
                readLenientField<String>(fields, shoppingListItemNameField) ??
                '',
            quantity: Value(
              readLenientField<num>(
                fields,
                shoppingListItemQuantityField,
              )?.toDouble(),
            ),
            unit: Value(
              readLenientField<String>(fields, shoppingListItemUnitField),
            ),
            category:
                readLenientField<String>(
                  fields,
                  shoppingListItemCategoryField,
                ) ??
                MarketCategory.miscellaneous.key,
            checked: Value(
              readLenientField<bool>(fields, shoppingListItemCheckedField) ??
                  false,
            ),
            language:
                readLenientField<String>(
                  fields,
                  shoppingListItemLanguageField,
                ) ??
                '',
            createdAt: time,
            changedAt: time,
            changedBy: Value(ownMemberId),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    if (ownMemberId == null) {
      return;
    }
    final memberIdsOfScope = database.selectOnly(database.syncMembers)
      ..addColumns([database.syncMembers.memberId])
      ..where(database.syncMembers.scopeId.equals(scopeId));
    // The server sends every entry its records name, so only an item it does
    // not have can name a missing one.
    await (database.update(database.shoppingListItems)..where(
          (item) =>
              item.scopeId.equals(scopeId) &
              item.id.equals(recordId) &
              item.changedBy.isNotInQuery(memberIdsOfScope),
        ))
        .write(ShoppingListItemsCompanion(changedBy: Value(ownMemberId)));
  }

  @override
  Future<void> updateRecordIfPresent(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {
    final changes = ShoppingListItemsCompanion(
      name: switch (fields) {
        {shoppingListItemNameField: final String itemName} => Value(itemName),
        _ => const Value.absent(),
      },
      quantity: switch (fields) {
        {shoppingListItemQuantityField: final num? quantity} => Value(
          quantity?.toDouble(),
        ),
        _ => const Value.absent(),
      },
      unit: switch (fields) {
        {shoppingListItemUnitField: final String? unit} => Value(unit),
        _ => const Value.absent(),
      },
      category: switch (fields) {
        {shoppingListItemCategoryField: final String category} => Value(
          category,
        ),
        _ => const Value.absent(),
      },
      checked: switch (fields) {
        {shoppingListItemCheckedField: final bool checked} => Value(checked),
        _ => const Value.absent(),
      },
    );
    if (changes.toColumns(false).isEmpty) {
      return;
    }
    await (database.update(database.shoppingListItems)..where(
          (item) => item.scopeId.equals(scopeId) & item.id.equals(recordId),
        ))
        .write(
          changes.copyWith(
            changedAt: Value(time),
            changedBy: Value(await _ownMemberId(database, scopeId)),
          ),
        );
  }

  /// `null` until the server has confirmed a list created on this device.
  Future<String?> _ownMemberId(AppDatabase database, String scopeId) async {
    final ownMember =
        await (database.select(
              database.syncMembers,
            )..where((member) => member.scopeId.equals(scopeId) & member.isOwn))
            .getSingleOrNull();
    return ownMember?.memberId;
  }

  @override
  Future<void> deleteRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
  }) =>
      (database.delete(database.shoppingListItems)..where(
            (item) => item.scopeId.equals(scopeId) & item.id.equals(recordId),
          ))
          .go();

  @override
  Future<void> deleteScopeRecords(
    AppDatabase database,
    String scopeId, {
    Set<String> keptRecordIds = const {},
  }) =>
      (database.delete(database.shoppingListItems)..where(
            (item) =>
                item.scopeId.equals(scopeId) & item.id.isNotIn(keptRecordIds),
          ))
          .go();

  @override
  Future<void> deleteAllRecords(AppDatabase database) =>
      database.delete(database.shoppingListItems).go();

  @override
  Future<String?> scopeLabel(AppDatabase database, String scopeId) async =>
      null;
}
