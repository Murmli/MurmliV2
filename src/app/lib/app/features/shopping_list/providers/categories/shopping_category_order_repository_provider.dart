import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/database/app_database_provider.dart';
import '../../../../core/sync/sync_core.dart';
import '../../data/categories/drift_shopping_category_order_repository.dart';
import '../../data/categories/shopping_category_order_repository.dart';

part 'shopping_category_order_repository_provider.g.dart';

@Riverpod(keepAlive: true)
ShoppingCategoryOrderRepository shoppingCategoryOrderRepository(Ref ref) =>
    DriftShoppingCategoryOrderRepository(
      ref.watch(appDatabaseProvider),
      ref.watch(syncCoreProvider),
    );
