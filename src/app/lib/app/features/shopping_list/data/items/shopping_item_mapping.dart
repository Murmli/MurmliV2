import '../../../../core/database/app_database.dart';
import '../../models/categories/market_category.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/items/recipe_link.dart';
import '../../models/items/shopping_item.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../../sync/shopping_list_item_fields.dart';
import '../shopping_list_exceptions.dart';

ShoppingItem shoppingItemOf(
  ShoppingListItemRow row,
  ShoppingListItemRecipeRow? recipe,
) => ShoppingItem(
  id: row.id,
  listId: row.scopeId,
  name: row.name,
  quantity: row.quantity,
  unitKey: row.unit,
  category:
      MarketCategory.fromKey(row.category) ?? MarketCategory.miscellaneous,
  checked: row.checked,
  aiPending: row.aiPending,
  language: row.language,
  createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
  changedAt: DateTime.fromMillisecondsSinceEpoch(row.changedAt, isUtc: true),
  changedBy: row.changedBy,
  recipeLink: recipe == null
      ? null
      : RecipeLink(recipeId: recipe.recipeId, recipeName: recipe.recipeName),
);

String requireValidItemName(String name) {
  final trimmedName = trimName(name);
  if (!isValidItemName(trimmedName)) {
    throw ShoppingListLimitExceededException(
      trimmedName.isEmpty
          ? ShoppingListLimit.itemNameEmpty
          : ShoppingListLimit.itemNameTooLong,
    );
  }
  return trimmedName;
}

double? requireValidQuantity(double? quantity) {
  if (quantity == null) {
    return null;
  }
  final rounded = roundQuantity(quantity);
  if (!isValidQuantity(rounded)) {
    throw const ShoppingListLimitExceededException(
      ShoppingListLimit.quantityOutOfRange,
    );
  }
  return rounded;
}

/// Quantity and unit always travel together as the group `amount`, each
/// independent of the other.
Map<String, Object?> createFieldsOf(NewShoppingItem draft, String language) => {
  shoppingListItemNameField: requireValidItemName(draft.name),
  shoppingListItemQuantityField: requireValidQuantity(draft.quantity),
  shoppingListItemUnitField: draft.unit?.key,
  shoppingListItemCategoryField: draft.category.key,
  shoppingListItemCheckedField: false,
  shoppingListItemLanguageField: language,
  if (draft.isFreeText) shoppingListItemFreeTextField: true,
};

/// The stored values of [item] for a new item that takes its place, also a unit
/// key this version does not know, which the limits then reject. With [isRaw],
/// the server refines the new item like the one it replaces.
Map<String, Object?> restoredFieldsOf(
  ShoppingItem item, {
  required bool isRaw,
}) => {..._valueFieldsOf(item), if (isRaw) shoppingListItemFreeTextField: true};

Map<String, Object?> _valueFieldsOf(ShoppingItem item) => {
  shoppingListItemNameField: item.name,
  shoppingListItemQuantityField: item.quantity,
  shoppingListItemUnitField: item.unitKey,
  shoppingListItemCategoryField: item.category.key,
  shoppingListItemCheckedField: item.checked,
  shoppingListItemLanguageField: item.language,
};

/// The complete record of [item] as the server sends it, to put the item back
/// after its held write was withdrawn.
Map<String, Object?> recordFieldsOf(ShoppingItem item) => {
  ..._valueFieldsOf(item),
  shoppingListItemAiPendingField: item.aiPending,
  shoppingListItemCreatedAtField: item.createdAt.millisecondsSinceEpoch,
  shoppingListItemChangedAtField: item.changedAt.millisecondsSinceEpoch,
  shoppingListItemChangedByField: item.changedBy,
};

/// The groups the user changed against [original] that also differ from the
/// stored row. A touched amount group sends quantity and unit as edited, never
/// one of them from the stored row.
Map<String, Object?> changedFieldsOf(
  ShoppingListItemRow stored,
  ShoppingItem original, {
  required String name,
  required double? quantity,
  required String? unitKey,
  required MarketCategory category,
}) => {
  if (name != original.name && name != stored.name)
    shoppingListItemNameField: name,
  if ((quantity != original.quantity || unitKey != original.unitKey) &&
      (quantity != stored.quantity || unitKey != stored.unit)) ...{
    shoppingListItemQuantityField: quantity,
    shoppingListItemUnitField: unitKey,
  },
  if (category != original.category && category.key != stored.category)
    shoppingListItemCategoryField: category.key,
};
