import 'dart:convert';

import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/data/shopping_list_repository.dart';
import 'package:app/app/features/shopping_list/models/shopping_list.dart';
import 'package:app/app/features/shopping_list/providers/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/sync/sync_test_setup.dart';

void main() {
  late SyncTestHarness harness;
  late ShoppingListRepository repository;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [ShoppingListDataType()],
    );
    repository = harness.container.read(shoppingListRepositoryProvider);
  });

  test('watchList without the list emits null', () async {
    expect(await repository.watchList('missing').first, isNull);
  });

  test('a write before the first completed sync throws SyncNotReadyException '
      'and changes nothing', () async {
    await expectLater(
      repository.createList('Groceries'),
      throwsA(isA<SyncNotReadyException>()),
    );

    expect(await harness.readCommands(), isEmpty);
    expect(
      await harness.database.select(harness.database.shoppingLists).get(),
      isEmpty,
    );
  });

  test('createList queues a create of the list in a new scope with the list id '
      'and the server state replaces its name', () async {
    await harness.completeFirstRound();

    final listId = await repository.createList('Groceries');

    final emissions = <ShoppingList?>[];
    final subscription = repository.watchList(listId).listen(emissions.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(emissions.last, ShoppingList(id: listId, name: 'Groceries'));

    final commands = await harness.readCommands();
    expect(commands, hasLength(1));
    expect(commands.single.kind, 'create');
    expect(commands.single.dataType, 'shoppingList');
    expect(commands.single.scopeId, listId);
    expect(commands.single.recordId, listId);
    expect(jsonDecode(commands.single.fields!), {'name': 'Groceries'});
    expect(await harness.readScopeIds(), contains(listId));
    final scope = await (harness.database.select(
      harness.database.syncScopes,
    )..where((scope) => scope.scopeId.equals(listId))).getSingle();
    expect(scope.kind, 'shoppingList');

    harness.server.answer(
      (requestBody) => harness.response(
        token: 'second-token',
        results: [
          for (final commandId in sentCommandIds(requestBody))
            commandResult(commandId, 'applied'),
        ],
        scopes: [
          scopeBlock(
            listId,
            kind: 'shoppingList',
            records: [
              {
                'dataType': 'shoppingList',
                'id': listId,
                'fields': {'name': 'Weekly'},
              },
            ],
          ),
        ],
      ),
    );
    expect(await harness.core.runRound(), roundOutcome);
    await pumpEventQueue();

    expect(emissions.last, ShoppingList(id: listId, name: 'Weekly'));
  });
}
