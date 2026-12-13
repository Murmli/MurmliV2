import '../../../../core/database/app_database.dart';
import '../../models/categories/market_category.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/items/recipe_link.dart';
import '../../models/items/shopping_item.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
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
  'name': requireValidItemName(draft.name),
  'quantity': requireValidQuantity(draft.quantity),
  'unit': draft.unit?.key,
  'category': draft.category.key,
  'checked': false,
  'language': language,
};

/// The stored values of [item] for a new item that takes its place, also a unit
/// key this version does not know, which the limits then reject.
Map<String, Object?> restoredFieldsOf(ShoppingItem item) => {
  'name': item.name,
  'quantity': item.quantity,
  'unit': item.unitKey,
  'category': item.category.key,
  'checked': item.checked,
  'language': item.language,
};

/// The complete record of [item] as the server sends it, to put the item back
/// after its held write was withdrawn.
Map<String, Object?> recordFieldsOf(ShoppingItem item) => {
  ...restoredFieldsOf(item),
  'createdAt': item.createdAt.millisecondsSinceEpoch,
  'changedAt': item.changedAt.millisecondsSinceEpoch,
  'changedBy': item.changedBy,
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
  if (name != original.name && name != stored.name) 'name': name,
  if ((quantity != original.quantity || unitKey != original.unitKey) &&
      (quantity != stored.quantity || unitKey != stored.unit)) ...{
    'quantity': quantity,
    'unit': unitKey,
  },
  if (category != original.category && category.key != stored.category)
    'category': category.key,
};
