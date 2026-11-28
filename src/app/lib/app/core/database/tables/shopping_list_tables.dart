import 'dart:convert';

import 'package:drift/drift.dart';

@DataClassName('ShoppingListRow')
class ShoppingLists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ShoppingListItemRow')
@TableIndex(name: 'shopping_list_items_scope_id', columns: {#scopeId})
class ShoppingListItems extends Table {
  TextColumn get id => text()();
  TextColumn get scopeId => text()();
  TextColumn get name => text()();
  RealColumn get quantity => real().nullable()();
  TextColumn get unit => text().nullable()();
  TextColumn get category => text()();
  BoolColumn get checked => boolean().withDefault(const Constant(false))();
  TextColumn get language => text()();
  IntColumn get createdAt => integer().nullable()();
  IntColumn get changedAt => integer().nullable()();
  TextColumn get changedBy => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ShoppingListItemRecipeRow')
class ShoppingListItemRecipes extends Table {
  TextColumn get itemId =>
      text().references(ShoppingListItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get recipeId => text()();
  TextColumn get recipeTitle => text()();
  RealColumn get quantity => real().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {itemId, recipeId};
}

/// The category order of the account, one row in its personal scope.
/// Keys this version does not know stay in [categories].
@DataClassName('ShoppingCategoryOrderRow')
class ShoppingCategoryOrders extends Table {
  TextColumn get scopeId => text()();
  TextColumn get categories => text().map(const KeyListConverter())();

  @override
  Set<Column<Object>> get primaryKey => {scopeId};
}

class KeyListConverter extends TypeConverter<List<String>, String> {
  const KeyListConverter();

  @override
  List<String> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as List<Object?>).cast<String>();

  @override
  String toSql(List<String> value) => jsonEncode(value);
}
