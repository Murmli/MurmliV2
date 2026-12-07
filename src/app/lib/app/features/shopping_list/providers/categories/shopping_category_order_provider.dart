import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../models/categories/market_category.dart';
import 'shopping_category_order_repository_provider.dart';

part 'shopping_category_order_provider.g.dart';

@riverpod
Stream<List<MarketCategory>> shoppingCategoryOrder(Ref ref) =>
    ref.watch(shoppingCategoryOrderRepositoryProvider).watchCategoryOrder();
