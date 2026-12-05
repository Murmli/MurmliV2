import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../models/category_order.dart';
import '../models/market_category.dart';
import 'shopping_category_order_repository.dart';

class DriftShoppingCategoryOrderRepository
    implements ShoppingCategoryOrderRepository {
  DriftShoppingCategoryOrderRepository(this._database);

  final AppDatabase _database;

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
}
