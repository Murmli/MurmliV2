import '../../../core/sync/data_types/sync_data_type.dart';
import '../models/writing/shopping_list_limit.dart';
import '../sync/shopping_list_data_type.dart';
import '../sync/shopping_list_item_data_type.dart';
import '../sync/shopping_list_item_fields.dart';

class ShoppingListLimitExceededException implements Exception {
  const ShoppingListLimitExceededException(this.limit);

  final ShoppingListLimit limit;

  @override
  String toString() => 'ShoppingListLimitExceededException: ${limit.name}';
}

class ShoppingListUnavailableException implements Exception {
  const ShoppingListUnavailableException();

  @override
  String toString() => 'ShoppingListUnavailableException';
}

class ShoppingListNotOwnedException implements Exception {
  const ShoppingListNotOwnedException();

  @override
  String toString() => 'ShoppingListNotOwnedException';
}

const _listType = ShoppingListDataType();
const _itemType = ShoppingListItemDataType();

Future<T> withShoppingListLimits<T>(Future<T> Function() write) async {
  try {
    return await write();
  } on SyncLimitExceededException catch (exception) {
    throw ShoppingListLimitExceededException(_limitOf(exception));
  }
}

ShoppingListLimit _limitOf(SyncLimitExceededException exception) =>
    switch ((exception.dataType, exception.field)) {
      (final dataType, shoppingListNameField) when dataType == _listType.name =>
        ShoppingListLimit.listNameTooLong,
      (final dataType, shoppingListItemNameField)
          when dataType == _itemType.name =>
        ShoppingListLimit.itemNameTooLong,
      (final dataType, shoppingListItemQuantityField)
          when dataType == _itemType.name =>
        ShoppingListLimit.quantityOutOfRange,
      _ => ShoppingListLimit.invalidValue,
    };
