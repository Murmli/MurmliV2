import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/database/app_database_provider.dart';
import '../../../../core/sync/sync_core.dart';
import '../../data/items/drift_shopping_item_repository.dart';
import '../../data/items/shopping_item_repository.dart';

part 'shopping_item_repository_provider.g.dart';

@Riverpod(keepAlive: true)
ShoppingItemRepository shoppingItemRepository(Ref ref) =>
    DriftShoppingItemRepository(
      ref.watch(appDatabaseProvider),
      ref.watch(syncCoreProvider),
    );
