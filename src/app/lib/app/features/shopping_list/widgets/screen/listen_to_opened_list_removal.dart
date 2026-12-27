import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../providers/lists/opened_shopping_list_provider.dart';
import '../../providers/lists/ready_shopping_lists_provider.dart';

/// Also reports a list the own account has removed, for which there is no
/// notice.
void listenToOpenedListRemoval(WidgetRef ref, void Function() onRemoved) =>
    ref.listen(openedShoppingListProvider.select((state) => state.listId), (
      previousListId,
      listId,
    ) {
      final lists = ref.read(readyShoppingListsProvider) ?? const [];
      if (previousListId != null &&
          !lists.any((list) => list.id == previousListId)) {
        onRemoved();
      }
    });
