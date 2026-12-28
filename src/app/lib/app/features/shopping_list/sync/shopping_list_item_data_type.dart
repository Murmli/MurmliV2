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
    await database
        .into(database.shoppingListItems)
        .insert(
          ShoppingListItemsCompanion.insert(
            id: recordId,
            scopeId: scopeId,
            name: switch (fields[shoppingListItemNameField]) {
              final String itemName => itemName,
              _ => '',
            },
            quantity: Value(switch (fields[shoppingListItemQuantityField]) {
              final num quantity => quantity.toDouble(),
              _ => null,
            }),
            unit: Value(switch (fields[shoppingListItemUnitField]) {
              final String unit => unit,
              _ => null,
            }),
            category: switch (fields[shoppingListItemCategoryField]) {
              final String category => category,
              _ => MarketCategory.miscellaneous.key,
            },
            checked: Value(switch (fields[shoppingListItemCheckedField]) {
              final bool checked => checked,
              _ => false,
            }),
            language: switch (fields[shoppingListItemLanguageField]) {
              final String language => language,
              _ => '',
            },
            createdAt: time,
            changedAt: time,
            changedBy: Value(await _ownMemberId(database, scopeId)),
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
