import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/data_types/sync_command_kind.dart';
import '../../../core/sync/data_types/sync_data_type.dart';
import '../../../core/sync/data_types/sync_field_reading.dart';
import '../models/categories/market_category.dart';
import '../models/items/measurement_unit.dart';
import '../models/writing/shopping_limits.dart';

/// An item of a shopping list. Category and unit keep keys this version does
/// not know, so they survive until a newer version can show them.
class ShoppingListItemDataType implements SyncDataType {
  const ShoppingListItemDataType();

  @override
  String get name => 'shoppingListItem';

  @override
  String? get rootScopeKind => null;

  @override
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields) {
    final isCreate = kind == SyncCommandKind.create;
    void check(String field, {required bool isRequired, required bool valid}) {
      if ((isRequired || fields.containsKey(field)) && !valid) {
        throw SyncLimitExceededException(dataType: name, field: field);
      }
    }

    check(
      'name',
      isRequired: isCreate,
      valid: switch (fields['name']) {
        final String itemName => isValidItemName(itemName),
        _ => false,
      },
    );
    final namesAmount =
        fields.containsKey('quantity') || fields.containsKey('unit');
    check(
      'quantity',
      isRequired: namesAmount,
      valid:
          fields.containsKey('quantity') &&
          switch (fields['quantity']) {
            null => true,
            final num quantity => isValidQuantity(quantity),
            _ => false,
          },
    );
    // A quantity-only edit sends the stored unit key back unchanged, and this
    // check has neither the record nor the database to compare it with.
    check(
      'unit',
      isRequired: namesAmount,
      valid:
          fields.containsKey('unit') &&
          switch (fields['unit']) {
            null => true,
            final String unit =>
              !isCreate || MeasurementUnit.fromKey(unit) != null,
            _ => false,
          },
    );
    check(
      'category',
      isRequired: isCreate,
      valid: switch (fields['category']) {
        final String category => MarketCategory.fromKey(category) != null,
        _ => false,
      },
    );
    check('checked', isRequired: false, valid: fields['checked'] is bool);
    check(
      'language',
      isRequired: isCreate,
      valid:
          isCreate &&
          switch (fields['language']) {
            final String language => isValidLanguageCode(language),
            _ => false,
          },
    );
  }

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
            name: readRequiredField<String>(fields, 'name'),
            quantity: Value(
              readOptionalField<num>(fields, 'quantity')?.toDouble(),
            ),
            unit: Value(readOptionalField<String>(fields, 'unit')),
            category: readRequiredField<String>(fields, 'category'),
            checked: Value(readOptionalField<bool>(fields, 'checked') ?? false),
            language: readRequiredField<String>(fields, 'language'),
            createdAt: readRequiredField<int>(fields, 'createdAt'),
            changedAt: readRequiredField<int>(fields, 'changedAt'),
            changedBy: Value(readOptionalField<String>(fields, 'changedBy')),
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
            name: switch (fields['name']) {
              final String itemName => itemName,
              _ => '',
            },
            quantity: Value(switch (fields['quantity']) {
              final num quantity => quantity.toDouble(),
              _ => null,
            }),
            unit: Value(switch (fields['unit']) {
              final String unit => unit,
              _ => null,
            }),
            category: switch (fields['category']) {
              final String category => category,
              _ => MarketCategory.miscellaneous.key,
            },
            checked: Value(switch (fields['checked']) {
              final bool checked => checked,
              _ => false,
            }),
            language: switch (fields['language']) {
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
        {'name': final String itemName} => Value(itemName),
        _ => const Value.absent(),
      },
      quantity: switch (fields) {
        {'quantity': final num? quantity} => Value(quantity?.toDouble()),
        _ => const Value.absent(),
      },
      unit: switch (fields) {
        {'unit': final String? unit} => Value(unit),
        _ => const Value.absent(),
      },
      category: switch (fields) {
        {'category': final String category} => Value(category),
        _ => const Value.absent(),
      },
      checked: switch (fields) {
        {'checked': final bool checked} => Value(checked),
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
