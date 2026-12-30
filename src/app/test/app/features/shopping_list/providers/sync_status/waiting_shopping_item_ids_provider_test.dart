import 'dart:async';

import 'package:app/app/core/sync/status/waiting_record_ids_provider.dart';
import 'package:app/app/features/shopping_list/providers/sync_status/waiting_shopping_item_ids_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

void main() {
  test('an equal set of waiting items does not notify again', () async {
    final waitingIds = StreamController<Set<String>>();
    addTearDown(waitingIds.close);
    final container = ProviderContainer.test(
      overrides: [
        waitingRecordIdsProvider(
          scopeId: 'list',
          dataType: 'shoppingListItem',
        ).overrideWith((ref) => waitingIds.stream),
      ],
    );
    final notified = <Set<String>>[];
    container.listen(
      waitingShoppingItemIdsProvider('list'),
      (_, next) => notified.add(next),
    );

    for (final ids in [
      {'milk'},
      {'milk'},
      {'milk', 'bread'},
    ]) {
      waitingIds.add(ids);
      await container.pump();
      await pumpEventQueue();
    }

    expect(notified, [
      {'milk'},
      {'milk', 'bread'},
    ]);
  });
}
