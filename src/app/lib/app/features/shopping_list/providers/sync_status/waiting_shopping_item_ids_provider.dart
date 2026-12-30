import 'package:flutter/foundation.dart' show setEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/sync/status/waiting_record_ids_provider.dart';
import '../../sync/shopping_list_item_data_type.dart';

part 'waiting_shopping_item_ids_provider.g.dart';

/// The items of a list with changes that wait to be sent.
@riverpod
class WaitingShoppingItemIds extends _$WaitingShoppingItemIds {
  @override
  Set<String> build(String listId) =>
      ref
          .watch(
            waitingRecordIdsProvider(
              scopeId: listId,
              dataType: const ShoppingListItemDataType().name,
            ),
          )
          .value ??
      const {};

  // Every change of the sync activity brings a new set with the same ids.
  @override
  bool updateShouldNotify(Set<String> previous, Set<String> next) =>
      !setEquals(previous, next);
}
