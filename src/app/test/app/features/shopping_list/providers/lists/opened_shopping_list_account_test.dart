import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/models/lists/opened_shopping_list_state.dart';
import 'package:app/app/features/shopping_list/providers/lists/ready_shopping_lists_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/authentication.dart';
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;
import 'opened_shopping_list_removal_test.dart'
    show CollectedOpenedList, startWithLists;

Future<void> signInAs(CollectedOpenedList opened, Account? account) async {
  opened.harness.container.read(signedInAccountProvider.notifier).state =
      account;
  await pumpEventQueue();
}

Future<CollectedOpenedList> startWithAlphaAndBeta() => startWithLists([
  listBlock('list-a', 'Alpha'),
  listBlock('list-b', 'Beta'),
], openedListId: 'list-b');

void main() {
  test('signing out leaves no list opened and raises no notice', () async {
    final opened = await startWithAlphaAndBeta();
    expect(opened.current.listId, 'list-b');

    await signInAs(opened, null);

    expect(opened.current, const OpenedShoppingListState());
    expect(opened.harness.container.read(readyShoppingListsProvider), isNull);
    opened.expectNoNoticeEmitted();
  });

  test('switching to another account raises no notice and opens the start '
      'list after the first sync of that account', () async {
    final opened = await startWithAlphaAndBeta();

    await signInAs(opened, const Account(id: 'other-account'));

    expect(opened.current, const OpenedShoppingListState());
    await opened.harness.completeFirstRound(
      scopes: [listBlock('list-x', 'Xylophon'), listBlock('list-y', 'Apfel')],
    );
    await pumpEventQueue();
    expect(opened.current, const OpenedShoppingListState(listId: 'list-y'));
    opened.expectNoNoticeEmitted();
  });

  test('signing in again after signing out opens the remembered list after '
      'the first sync', () async {
    final opened = await startWithAlphaAndBeta();
    await signInAs(opened, null);

    await signInAs(opened, const Account(id: accountId));
    expect(opened.current, const OpenedShoppingListState());
    await opened.harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
    );
    await pumpEventQueue();

    expect(opened.current, const OpenedShoppingListState(listId: 'list-b'));
    opened.expectNoNoticeEmitted();
  });

  test('a list awaited by the previous account is not opened for the next '
      'one', () async {
    final opened = await startWithAlphaAndBeta();
    opened.notifier.openWhenAvailable('list-y');

    await signInAs(opened, const Account(id: 'other-account'));
    await opened.harness.completeFirstRound(
      scopes: [listBlock('list-x', 'Apfel'), listBlock('list-y', 'Xylophon')],
    );
    await pumpEventQueue();

    expect(opened.current.listId, 'list-x');
  });

  group(
    'while the first sync flag still reads true after the account change',
    () {
      late StreamController<bool> firstSyncCompleted;

      setUp(() {
        firstSyncCompleted = StreamController<bool>()..add(true);
        addTearDown(() => unawaited(firstSyncCompleted.close()));
      });

      Future<CollectedOpenedList> startWithLaggingFlag() => startWithLists(
        [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
        openedListId: 'list-b',
        overrides: [
          firstSyncCompletedProvider.overrideWith(
            (ref) => firstSyncCompleted.stream,
          ),
        ],
      );

      test('signing out raises no notice from the wiped lists', () async {
        final opened = await startWithLaggingFlag();

        await signInAs(opened, null);

        expect(opened.current, const OpenedShoppingListState());
        opened.expectNoNoticeEmitted();
      });

      test('switching the account ignores the wiped lists until the flag '
          'turns false', () async {
        final opened = await startWithLaggingFlag();

        await signInAs(opened, const Account(id: 'other-account'));
        expect(opened.current, const OpenedShoppingListState());
        firstSyncCompleted.add(false);
        await pumpEventQueue();
        await opened.harness.completeFirstRound(
          scopes: [
            listBlock('list-x', 'Xylophon'),
            listBlock('list-y', 'Apfel'),
          ],
        );
        firstSyncCompleted.add(true);
        await pumpEventQueue();

        expect(opened.current, const OpenedShoppingListState(listId: 'list-y'));
        opened.expectNoNoticeEmitted();
      });
    },
  );
}
