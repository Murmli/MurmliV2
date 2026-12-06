import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/features/shopping_list/models/opened_shopping_list_state.dart';
import 'package:app/app/features/shopping_list/models/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/sync/sync_test_setup.dart';
import '../data/drift_shopping_list_repository_test.dart' show listBlock;

Future<SyncTestHarness> startHarness({
  Map<String, Object> storedPreferences = const {},
}) async {
  final harness = await SyncTestHarness.start(
    dataTypes: const [ShoppingListDataType(), ShoppingListItemDataType()],
    storedPreferences: storedPreferences,
  );
  harness.container.listen(openedShoppingListProvider, (_, _) {});
  return harness;
}

void main() {
  test('start opens the remembered list', () async {
    final harness = await startHarness(
      storedPreferences: {PreferenceKeys.lastOpenedShoppingListId: 'list-b'},
    );

    await harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
    );
    await pumpEventQueue();

    expect(
      harness.container.read(openedShoppingListProvider),
      const OpenedShoppingListState(listId: 'list-b'),
    );
  });

  test('createList after the first sync opens the new list without a round and remembers it', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(scopes: [listBlock('list-a', 'Alpha')]);
    await pumpEventQueue();

    final result = await harness.container
        .read(openedShoppingListProvider.notifier)
        .createList('  Party  ');
    await pumpEventQueue();

    final createdListId = (await harness.readCommands()).single.recordId;
    expect(result, const ShoppingWriteResult.written());
    expect(
      harness.container.read(openedShoppingListProvider),
      OpenedShoppingListState(listId: createdListId),
    );
    expect(
      harness.container
          .read(sharedPreferencesProvider)
          .getString(PreferenceKeys.lastOpenedShoppingListId),
      createdListId,
    );
    expect(harness.server.requests, hasLength(1));
  });

  test(
    'createList before the first sync returns notReady and opens no list',
    () async {
      final harness = await startHarness();

      final result = await harness.container
          .read(openedShoppingListProvider.notifier)
          .createList('Party');

      expect(result, const ShoppingWriteResult.notReady());
      expect(
        harness.container.read(openedShoppingListProvider),
        const OpenedShoppingListState(),
      );
    },
  );

  test('start without a remembered list opens the first list by name '
      'ignoring case and accents and does not remember it', () async {
    final harness = await startHarness();

    await harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Birnen'), listBlock('list-b', 'äpfel')],
    );
    await pumpEventQueue();

    expect(
      harness.container.read(openedShoppingListProvider),
      const OpenedShoppingListState(listId: 'list-b'),
    );
    expect(
      harness.container
          .read(sharedPreferencesProvider)
          .getString(PreferenceKeys.lastOpenedShoppingListId),
      isNull,
    );
  });

  test('start with a remembered list that no longer exists opens the first '
      'list by name and keeps the stored id', () async {
    final harness = await startHarness(
      storedPreferences: {PreferenceKeys.lastOpenedShoppingListId: 'list-gone'},
    );

    await harness.completeFirstRound(
      scopes: [listBlock('list-b', 'Beta'), listBlock('list-a', 'Alpha')],
    );
    await pumpEventQueue();

    expect(
      harness.container.read(openedShoppingListProvider),
      const OpenedShoppingListState(listId: 'list-a'),
    );
    expect(
      harness.container
          .read(sharedPreferencesProvider)
          .getString(PreferenceKeys.lastOpenedShoppingListId),
      'list-gone',
    );
  });

  test('start without any list leaves no list opened', () async {
    final harness = await startHarness();

    await harness.completeFirstRound();
    await pumpEventQueue();

    expect(
      harness.container.read(openedShoppingListProvider),
      const OpenedShoppingListState(),
    );
  });

  test('open opens the given list and remembers it', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
    );
    await pumpEventQueue();

    harness.container.read(openedShoppingListProvider.notifier).open('list-b');
    await pumpEventQueue();

    expect(
      harness.container.read(openedShoppingListProvider),
      const OpenedShoppingListState(listId: 'list-b'),
    );
    expect(
      harness.container
          .read(sharedPreferencesProvider)
          .getString(PreferenceKeys.lastOpenedShoppingListId),
      'list-b',
    );
  });
}
