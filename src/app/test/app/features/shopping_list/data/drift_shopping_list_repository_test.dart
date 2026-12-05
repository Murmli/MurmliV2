import 'dart:convert';

import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/data/shopping_list_repository.dart';
import 'package:app/app/features/shopping_list/models/market_category.dart';
import 'package:app/app/features/shopping_list/models/shopping_list.dart';
import 'package:app/app/features/shopping_list/models/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/providers/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/sync/sync_test_setup.dart';

Map<String, Object?> listBlock(
  String listId,
  String name, {
  String ownRole = 'owner',
  List<Object?> items = const [],
}) => scopeBlock(
  listId,
  kind: 'shoppingList',
  fullState: true,
  records: [
    {
      'dataType': 'shoppingList',
      'id': listId,
      'fields': {'name': name},
    },
    ...items,
  ],
  members: [ownMember(ownRole)],
);

Map<String, Object?> ownMember(String role) => {
  'memberId': 'own-member',
  'name': 'Me',
  'role': role,
  'state': 'active',
  'isOwn': true,
};

Map<String, Object?> itemRecord(String itemId, {bool checked = false}) => {
  'dataType': 'shoppingListItem',
  'id': itemId,
  'fields': {
    'name': 'Milk',
    'category': MarketCategory.miscellaneous.key,
    'checked': checked,
    'language': 'en',
    'createdAt': 1,
    'changedAt': 1,
  },
};

void main() {
  late SyncTestHarness harness;
  late ShoppingListRepository repository;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [ShoppingListDataType(), ShoppingListItemDataType()],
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

  test('watchList emits only the requested list among several', () async {
    await harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
    );

    expect(
      await repository.watchList('list-b').first,
      ShoppingList(id: 'list-b', name: 'Beta'),
    );
  });

  test('watchLists orders by name and counts only unchecked items per list, '
      'a list without items counts zero', () async {
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-b',
          'Beta',
          items: [
            itemRecord('item-1'),
            itemRecord('item-2'),
            itemRecord('item-3', checked: true),
          ],
        ),
        listBlock('list-a', 'Alpha'),
      ],
    );

    expect(await repository.watchLists().first, const [
      ShoppingListSummary(
        id: 'list-a',
        name: 'Alpha',
        openItemCount: 0,
        isOwned: true,
      ),
      ShoppingListSummary(
        id: 'list-b',
        name: 'Beta',
        openItemCount: 2,
        isOwned: true,
      ),
    ]);
  });

  test('watchLists sorts names ignoring case and folding accents to the '
      'base letter', () async {
    const names = ['Zoo', 'ärger', 'einkauf', 'Ärger', 'Äpfel', 'Apfel'];
    await harness.completeFirstRound(
      scopes: [
        for (final (index, name) in names.indexed)
          listBlock('list-$index', name),
      ],
    );

    final summaries = await repository.watchLists().first;

    expect(
      [for (final summary in summaries) summary.name],
      ['Apfel', 'Äpfel', 'Ärger', 'ärger', 'einkauf', 'Zoo'],
    );
  });

  test('watchLists marks a list as not owned while the own member entry has '
      'the role member and as owned after the server makes it owner', () async {
    await harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Alpha', ownRole: 'member')],
    );
    final emissions = <List<ShoppingListSummary>>[];
    final subscription = repository.watchLists().listen(emissions.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(emissions.last.single.isOwned, isFalse);

    harness.server.answer(
      (_) => harness.response(
        token: 'second-token',
        scopes: [
          scopeBlock(
            'list-a',
            kind: 'shoppingList',
            members: [ownMember('owner')],
          ),
        ],
      ),
    );
    expect(await harness.core.runRound(), roundOutcome);
    await pumpEventQueue();

    expect(emissions.last.single.isOwned, isTrue);
  });

  test('watchLists marks a list created on this device as owned', () async {
    await harness.completeFirstRound();

    final listId = await repository.createList('Groceries');

    expect(await repository.watchLists().first, [
      ShoppingListSummary(
        id: listId,
        name: 'Groceries',
        openItemCount: 0,
        isOwned: true,
      ),
    ]);
  });
}
