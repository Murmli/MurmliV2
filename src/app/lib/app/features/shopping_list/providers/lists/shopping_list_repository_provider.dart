import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/database/app_database_provider.dart';
import '../../../../core/sync/sync_core.dart';
import '../../data/lists/drift_shopping_list_repository.dart';
import '../../data/lists/shopping_list_repository.dart';

part 'shopping_list_repository_provider.g.dart';

@Riverpod(keepAlive: true)
ShoppingListRepository shoppingListRepository(Ref ref) =>
    DriftShoppingListRepository(
      ref.watch(appDatabaseProvider),
      ref.watch(syncCoreProvider),
    );
