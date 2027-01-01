import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/features/shopping_list/models/lists/opened_shopping_list_state.dart';
import 'package:app/app/features/shopping_list/models/lists/vanished_shopping_list.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

class CollectedOpenedList {
  CollectedOpenedList(this.harness, this.states, this.subscription);

  final SyncTestHarness harness;
  final List<OpenedShoppingListState> states;
  final ProviderSubscription<OpenedShoppingListState> subscription;

  OpenedShoppingListState get current =>
      harness.container.read(openedShoppingListProvider);

  OpenedShoppingList get notifier =>
      harness.container.read(openedShoppingListProvider.notifier);

  String? get rememberedListId => harness.container
      .read(sharedPreferencesProvider)
      .getString(PreferenceKeys.lastOpenedShoppingListId);

  void expectNoNoticeEmitted() {
    expect(states.every((state) => state.notice == null), isTrue);
  }

  Future<void> removeFromServer(
    String listId, {
    bool removedByOwnAccount = false,
  }) async {
    harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        removedScopes: [
          {'scopeId': listId, 'removedByOwnAccount': removedByOwnAccount},
        ],
      ),
    );
    await harness.core.runRound();
    await pumpEventQueue();
  }
}

Future<CollectedOpenedList> startWithLists(
  List<Object?> scopes, {
  String? openedListId,
  List<Override> overrides = const [],
}) async {
  final harness = await SyncTestHarness.start(
    dataTypes: const [ShoppingListDataType(), ShoppingListItemDataType()],
    storedPreferences: {PreferenceKeys.lastOpenedShoppingListId: ?openedListId},
    overrides: overrides,
  );
  final states = <OpenedShoppingListState>[];
  final subscription = harness.container.listen(
    openedShoppingListProvider,
    (_, next) => states.add(next),
  );
  await harness.completeFirstRound(scopes: scopes);
  await pumpEventQueue();
  return CollectedOpenedList(harness, states, subscription);
}

Future<CollectedOpenedList> startWithAlphaBetaGamma(String openedListId) =>
    startWithLists([
      listBlock('list-a', 'Alpha'),
      listBlock('list-b', 'Beta'),
      listBlock('list-c', 'Gamma'),
    ], openedListId: openedListId);

void main() {
  group('deleteList', () {
    test(
      'of the opened list opens the following list without a notice',
      () async {
        final opened = await startWithAlphaBetaGamma('list-b');

        final result = await opened.notifier.deleteList('list-b');
        await pumpEventQueue();

        expect(result, const ShoppingWriteResult.written());
        expect(opened.current, const OpenedShoppingListState(listId: 'list-c'));
        opened.expectNoNoticeEmitted();
      },
    );

    test(
      'of the opened last list opens the previous list without a notice',
      () async {
        final opened = await startWithAlphaBetaGamma('list-c');

        await opened.notifier.deleteList('list-c');
        await pumpEventQueue();

        expect(opened.current, const OpenedShoppingListState(listId: 'list-b'));
        opened.expectNoNoticeEmitted();
      },
    );

    test(
      'of the opened list opens the first list by name ignoring accents',
      () async {
        final opened = await startWithLists([
          listBlock('list-a', 'Birnen'),
          listBlock('list-b', 'äpfel'),
          listBlock('list-c', 'Zitronen'),
        ], openedListId: 'list-b');

        await opened.notifier.deleteList('list-b');
        await pumpEventQueue();

        expect(opened.current, const OpenedShoppingListState(listId: 'list-a'));
        opened.expectNoNoticeEmitted();
      },
    );

    test('of the only list leaves no list opened without a notice', () async {
      final opened = await startWithLists([listBlock('list-a', 'Alpha')]);

      final result = await opened.notifier.deleteList('list-a');
      await pumpEventQueue();

      expect(result, const ShoppingWriteResult.written());
      expect(opened.current, const OpenedShoppingListState());
      opened.expectNoNoticeEmitted();
    });

    test('of a list that is not opened keeps the opened list', () async {
      final opened = await startWithAlphaBetaGamma('list-a');

      await opened.notifier.deleteList('list-b');
      await pumpEventQueue();

      expect(opened.current, const OpenedShoppingListState(listId: 'list-a'));
      opened.expectNoNoticeEmitted();
    });

    test('of a list the account does not own is refused and keeps it '
        'opened, a later removal from outside raises the notice', () async {
      final opened = await startWithLists([
        listBlock('list-a', 'Alpha', ownRole: 'member'),
        listBlock('list-b', 'Beta'),
      ], openedListId: 'list-a');

      final result = await opened.notifier.deleteList('list-a');
      await pumpEventQueue();

      expect(result, const ShoppingWriteResult.notOwned());
      expect(opened.current, const OpenedShoppingListState(listId: 'list-a'));
      await opened.removeFromServer('list-a');

      expect(
        opened.current,
        const OpenedShoppingListState(
          listId: 'list-b',
          notice: VanishedShoppingList(listId: 'list-a', listName: 'Alpha'),
        ),
      );
    });
  });

  group('a list that vanishes from the list stream', () {
    test(
      'and is opened raises the notice and opens the following list',
      () async {
        final opened = await startWithAlphaBetaGamma('list-b');

        await opened.removeFromServer('list-b');

        expect(
          opened.current,
          const OpenedShoppingListState(
            listId: 'list-c',
            notice: VanishedShoppingList(listId: 'list-b', listName: 'Beta'),
          ),
        );
        expect(opened.rememberedListId, 'list-c');
      },
    );

    test(
      'as the only list raises the notice and leaves no list opened',
      () async {
        final opened = await startWithLists([listBlock('list-a', 'Alpha')]);

        await opened.removeFromServer('list-a');

        expect(
          opened.current,
          const OpenedShoppingListState(
            notice: VanishedShoppingList(listId: 'list-a', listName: 'Alpha'),
          ),
        );
      },
    );

    test('because the own account left or deleted it, also on another device, '
        'opens the following list without a notice', () async {
      final opened = await startWithAlphaBetaGamma('list-b');

      await opened.removeFromServer('list-b', removedByOwnAccount: true);

      expect(opened.current, const OpenedShoppingListState(listId: 'list-c'));
      opened.expectNoNoticeEmitted();
    });

    test('because the account may not create it opens another list without a '
        'notice', () async {
      final opened = await startWithLists([listBlock('list-a', 'Alpha')]);
      await opened.notifier.createList('Beta');
      await pumpEventQueue();
      final createdListId = opened.current.listId!;
      opened.harness.server.answer(
        (requestBody) => opened.harness.response(
          token: 'second-token',
          results: [
            for (final commandId in sentCommandIds(requestBody))
              commandResult(
                commandId,
                'rejected',
                reason: 'accountMayNotWrite',
              ),
          ],
          removedScopes: [
            {'scopeId': createdListId, 'removedByOwnAccount': false},
          ],
        ),
      );

      await opened.harness.core.runRound();
      await pumpEventQueue();

      expect(opened.current, const OpenedShoppingListState(listId: 'list-a'));
      opened.expectNoNoticeEmitted();
    });

    test('because the owner removed the person after they had left and joined '
        'again raises the notice', () async {
      final opened = await startWithAlphaBetaGamma('list-b');
      await opened.removeFromServer('list-b', removedByOwnAccount: true);
      opened.harness.server.answer(
        (_) => opened.harness.response(
          token: 'third-token',
          scopes: [listBlock('list-b', 'Beta', ownRole: 'member')],
        ),
      );
      await opened.harness.core.runRound();
      await pumpEventQueue();
      opened.notifier.open('list-b');

      await opened.removeFromServer('list-b');

      expect(opened.current.notice?.listId, 'list-b');
    });

    test('without the server telling a reason, as after a discarded token, '
        'raises the notice', () async {
      final opened = await startWithAlphaBetaGamma('list-b');
      await opened.harness.core.discardToken();

      await opened.harness.completeFirstRound(
        scopes: [listBlock('list-a', 'Alpha')],
      );
      await pumpEventQueue();

      expect(opened.current.notice?.listId, 'list-b');
    });

    test('and is not opened raises no notice', () async {
      final opened = await startWithAlphaBetaGamma('list-a');

      await opened.removeFromServer('list-b');

      expect(opened.current, const OpenedShoppingListState(listId: 'list-a'));
      opened.expectNoNoticeEmitted();
    });

    test('without a name raises the notice with an empty name', () async {
      final opened = await startWithLists([
        listBlock('list-a', ''),
        listBlock('list-b', 'Beta'),
      ]);

      await opened.removeFromServer('list-a');

      expect(
        opened.current.notice,
        const VanishedShoppingList(listId: 'list-a', listName: ''),
      );
    });

    test(
      'together with its following list opens the next list that remains',
      () async {
        final opened = await startWithAlphaBetaGamma('list-b');
        opened.harness.server.answer(
          (_) => opened.harness.response(
            token: 'second-token',
            removedScopes: [
              {'scopeId': 'list-b', 'removedByOwnAccount': false},
              {'scopeId': 'list-c', 'removedByOwnAccount': false},
            ],
          ),
        );

        await opened.harness.core.runRound();
        await pumpEventQueue();

        expect(opened.current.listId, 'list-a');
        expect(opened.current.notice?.listId, 'list-b');
      },
    );
  });

  group('the notice', () {
    test('is cleared by acknowledgeNotice', () async {
      final opened = await startWithAlphaBetaGamma('list-b');
      await opened.removeFromServer('list-b');

      opened.notifier.acknowledgeNotice();

      expect(opened.current, const OpenedShoppingListState(listId: 'list-c'));
    });

    test('is cleared by opening a list', () async {
      final opened = await startWithAlphaBetaGamma('list-b');
      await opened.removeFromServer('list-b');

      opened.notifier.open('list-a');

      expect(opened.current, const OpenedShoppingListState(listId: 'list-a'));
    });

    test('is cleared by opening the list that is already opened', () async {
      final opened = await startWithAlphaBetaGamma('list-b');
      await opened.removeFromServer('list-b');

      opened.notifier.open('list-c');

      expect(opened.current, const OpenedShoppingListState(listId: 'list-c'));
    });

    test('stays while no listener is attached', () async {
      final opened = await startWithAlphaBetaGamma('list-b');
      await opened.removeFromServer('list-b');

      opened.subscription.close();
      await pumpEventQueue();

      expect(opened.current.notice?.listId, 'list-b');
    });
  });

  test('an awaited list that arrives in the round that removes the opened one '
      'is opened without a notice', () async {
    final opened = await startWithAlphaBetaGamma('list-b');
    opened.notifier.openWhenAvailable('list-joined');

    opened.harness.server.answer(
      (_) => opened.harness.response(
        token: 'second-token',
        scopes: [listBlock('list-joined', 'Joined', ownRole: 'member')],
        removedScopes: [
          {'scopeId': 'list-b', 'removedByOwnAccount': false},
        ],
      ),
    );
    await opened.harness.core.runRound();
    await pumpEventQueue();

    expect(
      opened.current,
      const OpenedShoppingListState(listId: 'list-joined'),
    );
    opened.expectNoNoticeEmitted();
  });

  test('createList opens the new list and no state carries a notice', () async {
    final opened = await startWithLists([listBlock('list-a', 'Alpha')]);

    await opened.notifier.createList('Neu');
    await pumpEventQueue();

    final createdListId = (await opened.harness.readCommands()).single.recordId;
    expect(opened.current, OpenedShoppingListState(listId: createdListId));
    opened.expectNoNoticeEmitted();
  });
}
