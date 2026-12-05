import 'package:dart_mappable/dart_mappable.dart';

part 'shopping_list.mapper.dart';

@MappableClass()
class ShoppingList with ShoppingListMappable {
  const ShoppingList({required this.id, required this.name});

  final String id;
  final String name;
}
