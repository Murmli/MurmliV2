import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/features/shopping_list/models/lists/opened_shopping_list_state.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_opened_times_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/preferences.dart';
import '../../../../../helpers/provider_container.dart';
import '../../../../core/sync/sync_test_setup.dart';
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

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

Future<void> expectCreateRejected(
  SyncTestHarness harness,
  String name,
  ShoppingListLimit limit,
) async {
  final openedBefore = harness.container.read(openedShoppingListProvider);

  final result = await harness.container
      .read(openedShoppingListProvider.notifier)
      .createList(name);

  expect(openedBefore.listId, isNotNull);
  expect(result, ShoppingWriteResult.limitExceeded(limit));
  expect(await harness.readCommands(), isEmpty);
  expect(harness.container.read(openedShoppingListProvider), openedBefore);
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

  test('opening lists records when this device opened each of them', () async {
    final harness = await startHarness();
    final startedAt = harness.now;
    await harness.completeFirstRound(
      scopes: [
        listBlock('list-a', 'Alpha'),
        listBlock('list-b', 'Beta'),
        listBlock('list-c', 'Gamma'),
      ],
    );
    await pumpEventQueue();
    final openedList = harness.container.read(
      openedShoppingListProvider.notifier,
    );

    harness.now = startedAt.add(const Duration(minutes: 1));
    openedList.open('list-c');
    harness.now = startedAt.add(const Duration(minutes: 2));
    openedList.open('list-b');
    await pumpEventQueue();

    expect(harness.container.read(shoppingListOpenedTimesProvider), {
      'list-a': startedAt,
      'list-c': startedAt.add(const Duration(minutes: 1)),
      'list-b': startedAt.add(const Duration(minutes: 2)),
    });
    final restartedTimes = createContainer(await reopenPreferences())
        .read(shoppingListOpenedTimesProvider);
    expect(restartedTimes.keys, ['list-a', 'list-c', 'list-b']);
  });

  test(
    'opening a list drops the times of lists that no longer exist',
    () async {
      final harness = await startHarness(
        storedPreferences: {
          PreferenceKeys.shoppingListOpenedTimes: '{"list-gone":1}',
        },
      );
      await harness.completeFirstRound(
        scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
      );
      await pumpEventQueue();

      harness.container
          .read(openedShoppingListProvider.notifier)
          .open('list-b');
      await pumpEventQueue();

      expect(
        harness.container.read(shoppingListOpenedTimesProvider).keys,
        unorderedEquals(['list-a', 'list-b']),
      );
    },
  );

  test('open with an id that is not among the lists keeps the opened list and '
      'the remembered id', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
    );
    await pumpEventQueue();
    final notifier = harness.container.read(openedShoppingListProvider.notifier)
      ..open('list-b');
    await pumpEventQueue();

    notifier.open('list-gone');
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

  test('createList with a whitespace-only name returns limitExceeded and '
      'writes nothing', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(scopes: [listBlock('list-a', 'Alpha')]);
    await pumpEventQueue();

    await expectCreateRejected(harness, '   ', ShoppingListLimit.listNameEmpty);
  });

  test('createList with a name of 101 UTF-16 units after trimming returns '
      'limitExceeded and writes nothing', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(scopes: [listBlock('list-a', 'Alpha')]);
    await pumpEventQueue();

    await expectCreateRejected(
      harness,
      '  ${'x' * 101}  ',
      ShoppingListLimit.listNameTooLong,
    );
  });

  test('createList with a name of 100 UTF-16 units writes the list', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(scopes: [listBlock('list-a', 'Alpha')]);
    await pumpEventQueue();

    final result = await harness.container
        .read(openedShoppingListProvider.notifier)
        .createList('😀' * 50);

    expect(result, const ShoppingWriteResult.written());
    expect(await harness.readCommands(), hasLength(1));
  });

  test('createList at 42 own lists returns limitExceeded and writes nothing, '
      'a shared list does not count', () async {
    final harness = await startHarness();
    await harness.completeFirstRound(
      scopes: [
        for (var index = 0; index < 42; index++)
          listBlock('list-$index', 'List $index'),
        listBlock('shared', 'Shared', ownRole: 'member'),
      ],
    );
    await pumpEventQueue();

    await expectCreateRejected(
      harness,
      'One too many',
      ShoppingListLimit.listsPerAccount,
    );
  });

  group('openWhenAvailable', () {
    Future<SyncTestHarness> startWithAlphaAndBeta() async {
      final harness = await startHarness();
      await harness.completeFirstRound(
        scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
      );
      await pumpEventQueue();
      return harness;
    }

    Future<void> bringJoinedList(SyncTestHarness harness) async {
      harness.server.answer(
        (requestBody) => harness.response(
          token: 'later-token',
          results: [
            for (final commandId in sentCommandIds(requestBody))
              commandResult(commandId, 'applied'),
          ],
          scopes: [listBlock('list-joined', 'Joined', ownRole: 'member')],
        ),
      );
      await harness.core.runRound();
      await pumpEventQueue();
    }

    OpenedShoppingList openedList(SyncTestHarness harness) =>
        harness.container.read(openedShoppingListProvider.notifier);

    String? openedListId(SyncTestHarness harness) =>
        harness.container.read(openedShoppingListProvider).listId;

    test('opens a list that is already there at once', () async {
      final harness = await startWithAlphaAndBeta();

      openedList(harness).openWhenAvailable('list-b');

      expect(openedListId(harness), 'list-b');
    });

    test('keeps the opened list until the awaited one arrives', () async {
      final harness = await startWithAlphaAndBeta();

      openedList(harness).openWhenAvailable('list-joined');
      expect(openedListId(harness), 'list-a');
      await bringJoinedList(harness);

      expect(openedListId(harness), 'list-joined');
    });

    test('before the first sync wins over the remembered list', () async {
      final harness = await startHarness(
        storedPreferences: {PreferenceKeys.lastOpenedShoppingListId: 'list-a'},
      );

      openedList(harness).openWhenAvailable('list-b');
      await harness.completeFirstRound(
        scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
      );
      await pumpEventQueue();

      expect(openedListId(harness), 'list-b');
    });

    test('is dropped once another list is opened', () async {
      final harness = await startWithAlphaAndBeta();
      openedList(harness)
        ..openWhenAvailable('list-joined')
        ..open('list-b');

      await bringJoinedList(harness);

      expect(openedListId(harness), 'list-b');
    });

    test('is dropped once a list is created', () async {
      final harness = await startWithAlphaAndBeta();
      openedList(harness).openWhenAvailable('list-joined');
      await openedList(harness).createList('Party');
      final createdListId = openedListId(harness);

      await bringJoinedList(harness);

      expect(createdListId, isNot('list-a'));
      expect(openedListId(harness), createdListId);
    });
  });
}
