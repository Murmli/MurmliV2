import 'package:dart_mappable/dart_mappable.dart';

part 'shopping_list_limit.mapper.dart';

@MappableEnum()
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
