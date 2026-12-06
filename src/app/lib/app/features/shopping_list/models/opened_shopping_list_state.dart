import 'package:dart_mappable/dart_mappable.dart';

part 'opened_shopping_list_state.mapper.dart';

@MappableClass()
class OpenedShoppingListState with OpenedShoppingListStateMappable {
  const OpenedShoppingListState({this.listId});

  final String? listId;
}
