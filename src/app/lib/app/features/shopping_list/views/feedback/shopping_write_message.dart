import '../../../../../i18n/strings.g.dart';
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
    ShoppingListUnavailable() => null,
    ShoppingLimitExceeded(:final limit) => switch (limit) {
      ShoppingListLimit.itemsPerList => limits.itemsPerList,
      ShoppingListLimit.itemNameTooLong => limits.itemName,
      ShoppingListLimit.listNameTooLong => limits.listName,
      ShoppingListLimit.quantityOutOfRange => limits.quantity,
      ShoppingListLimit.listsPerAccount => limits.listsPerAccount,
      ShoppingListLimit.itemNameEmpty ||
      ShoppingListLimit.listNameEmpty ||
      ShoppingListLimit.invalidValue => limits.generic,
    },
  };
}
