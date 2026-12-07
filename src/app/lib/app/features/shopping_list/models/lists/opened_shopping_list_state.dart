import 'package:dart_mappable/dart_mappable.dart';

import 'vanished_shopping_list.dart';

part 'opened_shopping_list_state.mapper.dart';

@MappableClass()
class OpenedShoppingListState with OpenedShoppingListStateMappable {
  const OpenedShoppingListState({this.listId, this.notice});

  final String? listId;

  /// Set when the opened list disappeared from outside, until it is
  /// acknowledged or another list is opened.
  final VanishedShoppingList? notice;
}
