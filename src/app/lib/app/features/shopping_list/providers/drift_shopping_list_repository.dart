import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/database/app_database.dart';
import '../../../core/identifiers/new_uuid.dart';
import '../../../core/sync/sync_core.dart';
import '../../../core/sync/sync_data_type.dart';
import '../../../core/sync/sync_write_transaction.dart';
import '../models/market_category.dart';
import '../models/measurement_unit.dart';
import '../models/recipe_share.dart';
import '../models/shopping_list.dart';
import '../models/shopping_list_item.dart';
import '../models/shopping_list_summary.dart';
import '../sync/shopping_category_order_data_type.dart';
import '../sync/shopping_list_data_type.dart';
import '../sync/shopping_list_item_data_type.dart';
import 'shopping_list_repository.dart';

const _maxItemsPerList = 1000;
const _listType = ShoppingListDataType();
const _itemType = ShoppingListItemDataType();
const _categoryOrderType = ShoppingCategoryOrderDataType();

class DriftShoppingListRepository implements ShoppingListRepository {
  DriftShoppingListRepository(this._database, this._syncCore);

  final AppDatabase _database;
  final SyncCore _syncCore;

  $ShoppingListsTable get _lists => _database.shoppingLists;
  $ShoppingListItemsTable get _items => _database.shoppingListItems;
  $ShoppingListItemRecipesTable get _recipes =>
      _database.shoppingListItemRecipes;
  $ShoppingCategoryOrdersTable get _categoryOrders =>
      _database.shoppingCategoryOrders;

  // A list counts as owned unless the own member entry has a role other than
  // owner. A list created on this device has no member entries until the
  // server confirms it.
  Expression<bool> get _isOwned => notExistsQuery(
    _database.select(_database.syncMembers)..where(
      (member) =>
          member.scopeId.equalsExp(_lists.id) &
          member.isOwn &
          member.role.equals('owner').not(),
    ),
  );

  @override
  Stream<List<ShoppingListSummary>> watchLists() {
    final openItemCount = _items.id.count(filter: _items.checked.not());
    final isOwned = _isOwned;
    final query =
        _database.select(_lists).join([
            leftOuterJoin(
              _items,
              _items.scopeId.equalsExp(_lists.id),
              useColumns: false,
            ),
          ])
          ..addColumns([openItemCount, isOwned])
          ..groupBy([_lists.id]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          ShoppingListSummary(
            id: row.readTable(_lists).id,
            name: row.readTable(_lists).name,
            openItemCount: row.read(openItemCount)!,
            isOwned: row.read(isOwned)!,
          ),
      ]..sort(_byNameIgnoringCaseAndAccents),
    );
  }

  // SQLite folds only ASCII case; accents sort with their base letter.
  static int _byNameIgnoringCaseAndAccents(
    ShoppingListSummary first,
    ShoppingListSummary second,
  ) {
    final byBaseLetters = _foldToBaseLetters(first.name)
        .compareTo(_foldToBaseLetters(second.name));
    if (byBaseLetters != 0) {
      return byBaseLetters;
    }
    final byLowercaseName = first.name.toLowerCase().compareTo(
      second.name.toLowerCase(),
    );
    if (byLowercaseName != 0) {
      return byLowercaseName;
    }
    final byName = first.name.compareTo(second.name);
    return byName != 0 ? byName : first.id.compareTo(second.id);
  }

  @override
  Stream<ShoppingList?> watchList(String listId) {
    final query =
        _database.select(_lists).join([
            leftOuterJoin(_items, _items.scopeId.equalsExp(_lists.id)),
            leftOuterJoin(_recipes, _recipes.itemId.equalsExp(_items.id)),
          ])
          ..where(_lists.id.equals(listId))
          ..orderBy([
            OrderingTerm.asc(_items.createdAt),
            OrderingTerm.asc(_items.id),
            OrderingTerm.asc(_recipes.recipeId),
          ]);
    return query.watch().map(_shoppingListOf);
  }

  ShoppingList? _shoppingListOf(List<TypedResult> rows) {
    if (rows.isEmpty) {
      return null;
    }
    final list = rows.first.readTable(_lists);
    return ShoppingList(id: list.id, name: list.name, items: _itemsOf(rows));
  }

  List<ShoppingListItem> _itemsOf(Iterable<TypedResult> rows) {
    final itemRows = <String, ShoppingListItemRow>{};
    final sharesByItemId = <String, List<RecipeShare>>{};
    for (final row in rows) {
      final item = row.readTableOrNull(_items);
      if (item == null) {
        continue;
      }
      itemRows[item.id] = item;
      final shares = sharesByItemId.putIfAbsent(item.id, () => []);
      if (row.readTableOrNull(_recipes) case final recipe?) {
        shares.add(
          RecipeShare(
            recipeId: recipe.recipeId,
            recipeTitle: recipe.recipeTitle,
            quantity: recipe.quantity,
          ),
        );
      }
    }
    return [
      for (final item in itemRows.values)
        _shoppingListItemOf(item, sharesByItemId[item.id]!),
    ];
  }

  ShoppingListItem _shoppingListItemOf(
    ShoppingListItemRow row,
    List<RecipeShare> recipeShares,
  ) => ShoppingListItem(
    id: row.id,
    listId: row.scopeId,
    name: row.name,
    quantity: row.quantity,
    unit: _unitOf(row),
    category: _categoryOf(row),
    checked: row.checked,
    createdAt: _dateTimeOf(row.createdAt),
    changedAt: _dateTimeOf(row.changedAt),
    recipeShares: recipeShares,
  );

  MeasurementUnit? _unitOf(ShoppingListItemRow row) => switch (row.unit) {
    final unitKey? => MeasurementUnit.fromKey(unitKey),
    null => null,
  };

  MarketCategory _categoryOf(ShoppingListItemRow row) =>
      MarketCategory.fromKey(row.category) ?? MarketCategory.miscellaneous;

  DateTime? _dateTimeOf(int? milliseconds) => switch (milliseconds) {
    final milliseconds? => DateTime.fromMillisecondsSinceEpoch(
      milliseconds,
      isUtc: true,
    ),
    null => null,
  };

  @override
  Stream<List<MarketCategory>> watchCategoryOrder() =>
      (_database.select(_categoryOrders)..limit(1)).watchSingleOrNull().map(
        (row) => _categoryOrderOf(row?.categories ?? const []),
      );

  // A category the stored order does not name, such as a new one, goes
  // directly after the category that precedes it in the default order.
  List<MarketCategory> _categoryOrderOf(List<String> storedKeys) {
    final order = {for (final key in storedKeys) ?MarketCategory.fromKey(key)}
        .toList();
    for (final (index, category) in MarketCategory.values.indexed) {
      if (!order.contains(category)) {
        order.insert(
          index == 0 ? 0 : order.indexOf(MarketCategory.values[index - 1]) + 1,
          category,
        );
      }
    }
    return order;
  }

  @override
  Future<String> createList(String name) => _write((transaction) async {
    final count = _lists.id.count();
    final ownedListCount =
        await (_database.selectOnly(_lists)
              ..addColumns([count])
              ..where(_isOwned))
            .map((row) => row.read(count)!)
            .getSingle();
    if (ownedListCount >= maxOwnedShoppingLists) {
      throw const ShoppingListLimitExceededException(
        ShoppingListLimit.listsPerAccount,
      );
    }
    final listId = newUuid();
    await transaction.create(
      dataType: _listType,
      scopeId: listId,
      recordId: listId,
      fields: {'name': name},
    );
    return listId;
  });

  @override
  Future<void> renameList(String listId, String name) =>
      _write((transaction) async {
        final list = await _listRow(listId);
        if (list != null && list.name != name) {
          await transaction.setFields(
            dataType: _listType,
            scopeId: listId,
            recordId: listId,
            fields: {'name': name},
          );
        }
      });

  // Deleting the root record removes the scope with all its items.
  @override
  Future<void> deleteList(String listId) => _write((transaction) async {
    if (await _listRow(listId) != null) {
      await transaction.delete(
        dataType: _listType,
        scopeId: listId,
        recordId: listId,
      );
    }
  });

  Future<ShoppingListRow?> _listRow(String listId) => (_database.select(
    _lists,
  )..where((list) => list.id.equals(listId))).getSingleOrNull();

  @override
  Future<String> addItem({
    required String listId,
    required String name,
    required MarketCategory category,
    double? quantity,
    MeasurementUnit? unit,
  }) => _write((transaction) async {
    final count = _items.id.count();
    final itemCount =
        await (_database.selectOnly(_items)
              ..addColumns([count])
              ..where(_items.scopeId.equals(listId)))
            .map((row) => row.read(count)!)
            .getSingle();
    if (itemCount >= _maxItemsPerList) {
      throw const ShoppingListLimitExceededException(
        ShoppingListLimit.itemsPerList,
      );
    }
    final id = newUuid();
    await transaction.create(
      dataType: _itemType,
      scopeId: listId,
      recordId: id,
      fields: {
        'name': name,
        'quantity': quantity,
        'unit': unit?.key,
        'category': category.key,
        'checked': false,
        'language': LocaleSettings.currentLocale.languageCode,
      },
    );
    return id;
  });

  // Compared with the values shown, so an unknown category or unit from the
  // server is only overwritten when the user changed its group.
  @override
  Future<void> updateItem(
    String itemId, {
    required String name,
    required double? quantity,
    required MeasurementUnit? unit,
    required MarketCategory category,
  }) => _write((transaction) async {
    final row = await _itemRow(itemId);
    if (row == null) {
      return;
    }
    final fields = {
      if (name != row.name) 'name': name,
      if (quantity != row.quantity || unit != _unitOf(row)) ...{
        'quantity': quantity,
        'unit': unit?.key,
      },
      if (category != _categoryOf(row)) 'category': category.key,
    };
    if (fields.isNotEmpty) {
      await _setItemFields(transaction, row, fields);
    }
  });

  @override
  Future<void> setChecked(String itemId, {required bool checked}) =>
      _write((transaction) async {
        if (await _itemRow(itemId) case final row?) {
          await _setItemFields(transaction, row, {'checked': checked});
        }
      });

  @override
  Future<void> deleteItem(String itemId) => _write((transaction) async {
    if (await _itemRow(itemId) case final row?) {
      await _deleteItem(transaction, row);
    }
  });

  @override
  Future<void> setCategoryOrder(List<MarketCategory> categories) =>
      _write((transaction) async {
        final storedKeys = await _storedCategoryKeys(transaction);
        await _writeCategoryOrder(
          transaction,
          storedKeys,
          _withUnknownKeys(categories, storedKeys ?? const []),
        );
      });

  // The default order is an empty list, the record itself is never deleted.
  @override
  Future<void> resetCategoryOrder() => _write(
    (transaction) async => _writeCategoryOrder(
      transaction,
      await _storedCategoryKeys(transaction),
      const [],
    ),
  );

  Future<List<String>?> _storedCategoryKeys(
    SyncWriteTransaction transaction,
  ) async {
    final row =
        await (_database.select(_categoryOrders)..where(
              (order) => order.scopeId.equals(transaction.personalScopeId),
            ))
            .getSingleOrNull();
    return row?.categories;
  }

  // Keys of categories this version does not know go back directly after the
  // key they followed in the stored order, so they survive a reorder.
  List<String> _withUnknownKeys(
    List<MarketCategory> categories,
    List<String> storedKeys,
  ) {
    final keys = [for (final category in categories) category.key];
    String? previousKey;
    for (final key in storedKeys) {
      if (MarketCategory.fromKey(key) == null && !keys.contains(key)) {
        keys.insert(
          previousKey == null ? 0 : keys.indexOf(previousKey) + 1,
          key,
        );
      }
      previousKey = key;
    }
    return keys;
  }

  Future<void> _writeCategoryOrder(
    SyncWriteTransaction transaction,
    List<String>? storedKeys,
    List<String> keys,
  ) async {
    final scopeId = transaction.personalScopeId;
    if (storedKeys == null) {
      await transaction.create(
        dataType: _categoryOrderType,
        scopeId: scopeId,
        recordId: scopeId,
        fields: {'categories': keys},
      );
    } else if (!listEquals(storedKeys, keys)) {
      await transaction.setFields(
        dataType: _categoryOrderType,
        scopeId: scopeId,
        recordId: scopeId,
        fields: {'categories': keys},
      );
    }
  }

  @override
  Future<void> deleteCheckedItems(String listId) => _write((transaction) async {
    final checkedItems = await (_itemsQuery(
      listId,
    )..where((item) => item.checked)).get();
    for (final row in checkedItems) {
      await _deleteItem(transaction, row);
    }
  });

  @override
  Future<void> deleteRecipeItems(String listId) => _write((transaction) async {
    final query = _database.select(_items).join([
      innerJoin(_recipes, _recipes.itemId.equalsExp(_items.id)),
    ])..where(_items.scopeId.equals(listId));
    for (final item in _itemsOf(await query.get())) {
      final ownQuantity = item.ownQuantity;
      final row = (await _itemRow(item.id))!;
      if (ownQuantity == null || ownQuantity == 0) {
        await _deleteItem(transaction, row);
        continue;
      }
      await _setItemFields(transaction, row, {
        'quantity': ownQuantity,
        'unit': row.unit,
      });
      await (_database.delete(
        _recipes,
      )..where((recipe) => recipe.itemId.equals(item.id))).go();
    }
  });

  @override
  Future<void> deleteAllItems(String listId) => _write((transaction) async {
    for (final row in await _itemsQuery(listId).get()) {
      await _deleteItem(transaction, row);
    }
  });

  SimpleSelectStatement<$ShoppingListItemsTable, ShoppingListItemRow>
  _itemsQuery(String listId) =>
      _database.select(_items)..where((item) => item.scopeId.equals(listId));

  Future<ShoppingListItemRow?> _itemRow(String itemId) => (_database.select(
    _items,
  )..where((item) => item.id.equals(itemId))).getSingleOrNull();

  Future<void> _setItemFields(
    SyncWriteTransaction transaction,
    ShoppingListItemRow row,
    Map<String, Object?> fields,
  ) => transaction.setFields(
    dataType: _itemType,
    scopeId: row.scopeId,
    recordId: row.id,
    fields: fields,
  );

  Future<void> _deleteItem(
    SyncWriteTransaction transaction,
    ShoppingListItemRow row,
  ) => transaction.delete(
    dataType: _itemType,
    scopeId: row.scopeId,
    recordId: row.id,
  );

  Future<T> _write<T>(
    Future<T> Function(SyncWriteTransaction transaction) action,
  ) async {
    try {
      return await _syncCore.write(action);
    } on SyncLimitExceededException catch (exception) {
      final limit = switch ((exception.dataType, exception.field)) {
        (final dataType, 'name') when dataType == _itemType.name =>
          ShoppingListLimit.itemName,
        (final dataType, 'quantity') when dataType == _itemType.name =>
          ShoppingListLimit.quantity,
        (final dataType, 'name') when dataType == _listType.name =>
          ShoppingListLimit.listName,
        _ => null,
      };
      if (limit == null) {
        rethrow;
      }
      throw ShoppingListLimitExceededException(limit);
    }
  }
}

const _baseLettersByAccentedLetter = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'æ': 'ae',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'œ': 'oe',
  'ß': 'ss',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
};

String _foldToBaseLetters(String name) => name
    .toLowerCase()
    .split('')
    .map((character) => _baseLettersByAccentedLetter[character] ?? character)
    .join();
