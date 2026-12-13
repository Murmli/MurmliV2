import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../lists/opened_shopping_list_provider.dart';

part 'shopping_list_scroll_provider.g.dart';

const _backToTopOffset = 600.0;

@Riverpod(keepAlive: true)
class ShoppingListScrolledAway extends _$ShoppingListScrolledAway {
  @override
  bool build() => false;

  void reportOffset(double offset) => state = offset > _backToTopOffset;
}

@riverpod
bool shoppingListBackToTopAvailable(Ref ref) =>
    ref.watch(shoppingListScrolledAwayProvider) &&
    ref.watch(
      openedShoppingListProvider.select((state) => state.listId != null),
    );

@Riverpod(keepAlive: true)
class ShoppingListScrollToTopRequests
    extends _$ShoppingListScrollToTopRequests {
  @override
  int build() => 0;

  void request() => state++;
}
