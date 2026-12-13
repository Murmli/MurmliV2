import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../lists/opened_shopping_list_provider.dart';

part 'shopping_entry_example_counter_provider.g.dart';

/// Picks the example the entry field shows, modulo the number of examples.
/// Advances whenever another list opens and after each added item.
@Riverpod(keepAlive: true)
class ShoppingEntryExampleCounter extends _$ShoppingEntryExampleCounter {
  @override
  int build() {
    ref.listen(openedShoppingListProvider.select((opened) => opened.listId), (
      previousListId,
      listId,
    ) {
      if (listId != null && listId != previousListId) {
        advance();
      }
    });
    return 0;
  }

  void advance() => state++;
}
