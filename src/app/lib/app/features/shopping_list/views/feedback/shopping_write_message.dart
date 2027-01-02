import '../../../../../i18n/strings.g.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../../models/writing/shopping_write_result.dart';

String? shoppingWriteMessage(
  Translations translations,
  ShoppingWriteResult result,
) {
  final limits = translations.shoppingList.limits;
  return switch (result) {
    ShoppingWritten() ||
    ShoppingNotReady() ||
    ShoppingListUnavailable() ||
    ShoppingAccountMayNotWrite() => null,
    ShoppingListNotOwned() =>
      translations.shoppingList.sharing.members.ended.notOwner.message,
    ShoppingLimitExceeded(:final limit) => switch (limit) {
      ShoppingListLimit.itemsPerList => limits.itemsPerList(
        max: maxItemsPerList,
      ),
      ShoppingListLimit.itemNameTooLong => limits.itemName(
        max: maxItemNameLength,
      ),
      ShoppingListLimit.listNameTooLong => limits.listName(
        max: maxListNameLength,
      ),
      ShoppingListLimit.quantityOutOfRange => limits.quantity(max: maxQuantity),
      ShoppingListLimit.listsPerAccount => limits.listsPerAccount(
        max: maxOwnListsPerAccount,
      ),
      ShoppingListLimit.itemNameEmpty ||
      ShoppingListLimit.listNameEmpty ||
      ShoppingListLimit.invalidValue => limits.generic,
    },
  };
}
