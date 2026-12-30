import '../../../core/sync/data_types/sync_command_kind.dart';
import '../../../core/sync/data_types/sync_data_type.dart';
import '../models/categories/market_category.dart';
import '../models/items/measurement_unit.dart';
import '../models/writing/shopping_limits.dart';

const shoppingListItemNameField = 'name';
const shoppingListItemQuantityField = 'quantity';
const shoppingListItemUnitField = 'unit';
const shoppingListItemCategoryField = 'category';
const shoppingListItemCheckedField = 'checked';
const shoppingListItemFreeTextField = 'freeText';
const shoppingListItemAiPendingField = 'aiPending';
const shoppingListItemLanguageField = 'language';
const shoppingListItemCreatedAtField = 'createdAt';
const shoppingListItemChangedAtField = 'changedAt';
const shoppingListItemChangedByField = 'changedBy';

void checkShoppingListItemLimits({
  required String dataType,
  required SyncCommandKind kind,
  required Map<String, Object?> fields,
}) {
  final isCreate = kind == SyncCommandKind.create;
  void check(String field, {required bool isRequired, required bool valid}) {
    if ((isRequired || fields.containsKey(field)) && !valid) {
      throw SyncLimitExceededException(dataType: dataType, field: field);
    }
  }

  check(
    shoppingListItemNameField,
    isRequired: isCreate,
    valid: switch (fields[shoppingListItemNameField]) {
      final String itemName => isValidItemName(itemName),
      _ => false,
    },
  );
  final namesAmount =
      fields.containsKey(shoppingListItemQuantityField) ||
      fields.containsKey(shoppingListItemUnitField);
  check(
    shoppingListItemQuantityField,
    isRequired: namesAmount,
    valid:
        fields.containsKey(shoppingListItemQuantityField) &&
        switch (fields[shoppingListItemQuantityField]) {
          null => true,
          final num quantity => isValidQuantity(quantity),
          _ => false,
        },
  );
  // A quantity-only edit sends the stored unit key back unchanged, and this
  // check has neither the record nor the database to compare it with.
  check(
    shoppingListItemUnitField,
    isRequired: namesAmount,
    valid:
        fields.containsKey(shoppingListItemUnitField) &&
        switch (fields[shoppingListItemUnitField]) {
          null => true,
          final String unit =>
            !isCreate || MeasurementUnit.fromKey(unit) != null,
          _ => false,
        },
  );
  check(
    shoppingListItemCategoryField,
    isRequired: isCreate,
    valid: switch (fields[shoppingListItemCategoryField]) {
      final String category => MarketCategory.fromKey(category) != null,
      _ => false,
    },
  );
  check(
    shoppingListItemCheckedField,
    isRequired: false,
    valid: fields[shoppingListItemCheckedField] is bool,
  );
  check(
    shoppingListItemFreeTextField,
    isRequired: false,
    valid: isCreate && fields[shoppingListItemFreeTextField] is bool,
  );
  check(
    shoppingListItemLanguageField,
    isRequired: isCreate,
    valid:
        isCreate &&
        switch (fields[shoppingListItemLanguageField]) {
          final String language => isValidLanguageCode(language),
          _ => false,
        },
  );
}
