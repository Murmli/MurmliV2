import '../../../core/database/app_database.dart';
import '../models/market_category.dart';
import '../models/new_shopping_item.dart';
import '../models/recipe_link.dart';
import '../models/shopping_item.dart';
import '../models/shopping_limits.dart';
import 'shopping_list_exceptions.dart';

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
