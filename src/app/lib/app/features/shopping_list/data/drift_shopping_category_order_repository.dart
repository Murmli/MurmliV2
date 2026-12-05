import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/sync_core.dart';
import '../models/category_order.dart';
import '../models/market_category.dart';
import '../sync/shopping_category_order_data_type.dart';
import 'shopping_category_order_repository.dart';
import 'shopping_list_exceptions.dart';

/// Every write goes through the sync core and throws [SyncNotReadyException]
/// before the first completed sync of the signed-in account, without any
/// change.
class DriftShoppingCategoryOrderRepository
    implements ShoppingCategoryOrderRepository {
  DriftShoppingCategoryOrderRepository(this._database, this._syncCore);

  final AppDatabase _database;
  final SyncCore _syncCore;

  static const _orderType = ShoppingCategoryOrderDataType();
  static const _categoriesField = 'categories';

  $ShoppingCategoryOrdersTable get _orders => _database.shoppingCategoryOrders;

  @override
  Stream<List<MarketCategory>> watchCategoryOrder() =>
      (_database.select(_orders).join([
        innerJoin(
          _database.syncScopes,
          _database.syncScopes.scopeId.equalsExp(_orders.scopeId) &
              _database.syncScopes.kind.equals('personal'),
          useColumns: false,
        ),
      ])).watchSingleOrNull().map(
        (row) => resolveCategoryOrder(
          row?.readTable(_orders).categories ?? const [],
        ),
      );

  Future<List<String>?> _readStoredKeys(String personalScopeId) async =>
      (await (_database.select(_orders)
                ..where((order) => order.scopeId.equals(personalScopeId)))
              .getSingleOrNull())
          ?.categories;

  static void _requireEachCategoryOnce(List<MarketCategory> categories) {
    if (categories.length != MarketCategory.values.length ||
        categories.toSet().length != MarketCategory.values.length) {
      throw const ShoppingListLimitExceededException(
        ShoppingListLimit.invalidValue,
      );
    }
  }

  @override
  Future<void> setCategoryOrder(List<MarketCategory> categories) =>
      withShoppingListLimits(
        () => _syncCore.write((transaction) async {
          _requireEachCategoryOnce(categories);
          final scopeId = transaction.personalScopeId;
          final storedKeys = await _readStoredKeys(scopeId);
          final shownOrder = resolveCategoryOrder(storedKeys ?? const []);
          if (listEquals(categories, shownOrder)) {
            return;
          }
          final keys = categoryKeysForStorage(
            categories,
            storedKeys ?? const [],
          );
          if (storedKeys == null) {
            await transaction.create(
              dataType: _orderType,
              scopeId: scopeId,
              recordId: scopeId,
              fields: {_categoriesField: keys},
            );
          } else {
            await transaction.setFields(
              dataType: _orderType,
              scopeId: scopeId,
              recordId: scopeId,
              fields: {_categoriesField: keys},
            );
          }
        }),
      );

  @override
  Future<void> resetCategoryOrder() => withShoppingListLimits(
    () => _syncCore.write((transaction) async {
      final scopeId = transaction.personalScopeId;
      final storedKeys = await _readStoredKeys(scopeId);
      if (storedKeys == null || storedKeys.isEmpty) {
        return;
      }
      await transaction.setFields(
        dataType: _orderType,
        scopeId: scopeId,
        recordId: scopeId,
        fields: {_categoriesField: const <String>[]},
      );
    }),
  );
}
