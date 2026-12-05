import '../../../core/sync/sync_data_type.dart';
import '../sync/shopping_list_data_type.dart';
import '../sync/shopping_list_item_data_type.dart';

enum ShoppingListLimit {
  itemNameEmpty,
  itemNameTooLong,
  quantityOutOfRange,
  itemsPerList,
  listNameEmpty,
  listNameTooLong,
  listsPerAccount,

  /// A value without a limit of its own to show, such as a language code or a
  /// key. Only a caller that bypasses the typed API reaches it.
  invalidValue,
}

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
      (final dataType, 'name') when dataType == _itemType.name =>
        ShoppingListLimit.itemNameTooLong,
      (final dataType, 'quantity') when dataType == _itemType.name =>
        ShoppingListLimit.quantityOutOfRange,
      _ => ShoppingListLimit.invalidValue,
    };
