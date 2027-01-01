import 'dart:convert';

import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/data/lists/shopping_list_repository.dart';
import 'package:app/app/features/shopping_list/data/shopping_list_exceptions.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/account_statuses.dart';
import '../../../../core/sync/sync_test_setup.dart';

Map<String, Object?> listBlock(
  String listId,
  String name, {
  String ownRole = 'owner',
  bool isOwnershipOffered = false,
  List<Object?> items = const [],
  List<Object?> otherMembers = const [],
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
  members: [
    ownMember(ownRole, ownershipOffered: isOwnershipOffered),
    ...otherMembers,
  ],
);

Map<String, Object?> ownMember(String role, {bool ownershipOffered = false}) =>
    {
      ...serverMember(
        'own-member',
        name: 'Me',
        isOwn: true,
        ownershipOffered: ownershipOffered,
      ),
      'role': role,
    };

Map<String, Object?> otherMember(
  String memberId,
  String name, {
  String role = 'member',
  String state = 'active',
  bool ownershipOffered = false,
}) => {
  ...serverMember(memberId, name: name, ownershipOffered: ownershipOffered),
  'role': role,
  'state': state,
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

Matcher throwsLimit(ShoppingListLimit limit) => throwsA(
  isA<ShoppingListLimitExceededException>().having(
    (exception) => exception.limit,
    'limit',
    limit,
  ),
);

void main() {
  late SyncTestHarness harness;
  late ShoppingListRepository repository;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [
        ShoppingListDataType(),
        ShoppingListItemDataType(),
        AccountStatusDataType(),
      ],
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

  test(
    'createList and renameList with an invalid name before the first '
    'completed sync throw SyncNotReadyException and change nothing',
    () async {
      await expectLater(
        repository.createList('   '),
        throwsA(isA<SyncNotReadyException>()),
      );
      await expectLater(
        repository.renameList('list-a', 'x' * 101),
        throwsA(isA<SyncNotReadyException>()),
      );

      expect(await harness.readCommands(), isEmpty);
      expect(
        await harness.database.select(harness.database.shoppingLists).get(),
        isEmpty,
      );
    },
  );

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

  test('watchLists orders by name and counts the unchecked and all items per '
      'list, a list without items counts zero', () async {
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
        itemCount: 0,
        isOwned: true,
        isShared: false,
      ),
      ShoppingListSummary(
        id: 'list-b',
        name: 'Beta',
        openItemCount: 2,
        itemCount: 3,
        isOwned: true,
        isShared: false,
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

  test('watchLists marks only a list with another active member as '
      'shared', () async {
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          otherMembers: [otherMember('member-a', 'Anna')],
        ),
        listBlock('list-b', 'Beta'),
      ],
    );

    final summaries = await repository.watchLists().first;

    expect(
      [for (final summary in summaries) (summary.id, summary.isShared)],
      [('list-a', true), ('list-b', false)],
    );
  });

  test('watchLists does not count former members as sharing', () async {
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          otherMembers: [otherMember('member-a', 'Anna', state: 'former')],
        ),
      ],
    );

    final summaries = await repository.watchLists().first;

    expect(summaries.single.isShared, isFalse);
  });

  test('watchMembers emits the active members, and a former one keeps its '
      'place in the order of the colors', () async {
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          ownRole: 'member',
          otherMembers: [
            otherMember('member-c', 'Clara'),
            otherMember('member-b', 'Ben', state: 'former'),
            otherMember('member-a', 'Anna', role: 'owner'),
          ],
        ),
      ],
    );

    final members = await repository.watchMembers('list-a').first;

    expect(
      [
        for (final member in members)
          if (!member.isOwn) (member.name, member.isOwner, member.colorIndex),
      ],
      [('Anna', true, 0), ('Clara', false, 2)],
    );
    final own = members.singleWhere((member) => member.isOwn);
    expect((own.isOwner, own.colorIndex), (false, null));
  });

  test('watchPeople also names former members, with the colors of '
      'watchMembers', () async {
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          otherMembers: [
            otherMember('member-b', 'Ben'),
            otherMember('member-a', 'Anna', state: 'former'),
          ],
        ),
      ],
    );

    final people = await repository.watchPeople('list-a').first;
    final members = await repository.watchMembers('list-a').first;

    expect(
      people.keys,
      unorderedEquals(['member-a', 'member-b', 'own-member']),
    );
    expect(people['member-a']!.name, 'Anna');
    for (final member in members) {
      expect(people[member.id], member);
    }
  });

  test('watchLists marks a list created on this device as owned', () async {
    await harness.completeFirstRound();

    final listId = await repository.createList('Groceries');

    expect(await repository.watchLists().first, [
      ShoppingListSummary(
        id: listId,
        name: 'Groceries',
        openItemCount: 0,
        itemCount: 0,
        isOwned: true,
        isShared: false,
      ),
    ]);
  });

  Future<List<ShoppingListRow>> readListRows() =>
      harness.database.select(harness.database.shoppingLists).get();

  Future<void> expectNothingWritten({required int lists}) async {
    expect(await harness.readCommands(), isEmpty);
    expect(await readListRows(), hasLength(lists));
  }

  group('createList', () {
    test('stores the trimmed name', () async {
      await harness.completeFirstRound();

      final listId = await repository.createList('  Groceries  ');

      final commands = await harness.readCommands();
      expect(jsonDecode(commands.single.fields!), {'name': 'Groceries'});
      expect(await repository.watchList(listId).first, isNotNull);
    });

    test('accepts a name of 100 UTF-16 units', () async {
      await harness.completeFirstRound();

      await repository.createList('😀' * 50);

      expect(await readListRows(), hasLength(1));
    });

    test('rejects a name of only whitespace and writes nothing', () async {
      await harness.completeFirstRound();

      await expectLater(
        repository.createList('   '),
        throwsLimit(ShoppingListLimit.listNameEmpty),
      );

      await expectNothingWritten(lists: 0);
    });

    test('rejects a name over 100 UTF-16 units and writes nothing', () async {
      await harness.completeFirstRound();

      await expectLater(
        repository.createList('😀' * 51),
        throwsLimit(ShoppingListLimit.listNameTooLong),
      );

      await expectNothingWritten(lists: 0);
    });

    test('at 42 own lists throws the limit and changes nothing', () async {
      await harness.completeFirstRound(
        scopes: [
          for (var index = 0; index < 42; index++)
            listBlock('list-$index', 'List $index'),
        ],
      );

      await expectLater(
        repository.createList('One too many'),
        throwsLimit(ShoppingListLimit.listsPerAccount),
      );

      await expectNothingWritten(lists: 42);
    });

    test('does not count lists the account is only a member of', () async {
      await harness.completeFirstRound(
        scopes: [
          for (var index = 0; index < 41; index++)
            listBlock('list-$index', 'List $index'),
          listBlock('shared', 'Shared', ownRole: 'member'),
        ],
      );

      await repository.createList('Forty-second');

      expect(await harness.readCommands(), hasLength(1));
      expect(await readListRows(), hasLength(43));
    });

    test(
      'counts lists created on this device without a member entry',
      () async {
        await harness.completeFirstRound();
        for (var index = 0; index < 42; index++) {
          await repository.createList('List $index');
        }

        await expectLater(
          repository.createList('One too many'),
          throwsLimit(ShoppingListLimit.listsPerAccount),
        );

        expect(await readListRows(), hasLength(42));
        expect(await harness.readCommands(), hasLength(42));
      },
    );
  });

  group('renameList', () {
    setUp(() async {
      await harness.completeFirstRound(scopes: [listBlock('list-a', 'Alpha')]);
    });

    test('queues the trimmed name and shows it', () async {
      await repository.renameList('list-a', '  Beta  ');

      final command = (await harness.readCommands()).single;
      expect(command.kind, 'setFields');
      expect(command.scopeId, 'list-a');
      expect(command.recordId, 'list-a');
      expect(jsonDecode(command.fields!), {'name': 'Beta'});
      expect(
        await repository.watchList('list-a').first,
        ShoppingList(id: 'list-a', name: 'Beta'),
      );
    });

    test('queues nothing for the current name, also with spaces', () async {
      await repository.renameList('list-a', 'Alpha');
      await repository.renameList('list-a', '  Alpha ');

      expect(await harness.readCommands(), isEmpty);
    });

    test('rejects a name over 100 UTF-16 units and keeps the name', () async {
      await expectLater(
        repository.renameList('list-a', 'x' * 101),
        throwsLimit(ShoppingListLimit.listNameTooLong),
      );

      expect(await harness.readCommands(), isEmpty);
      expect(
        await repository.watchList('list-a').first,
        ShoppingList(id: 'list-a', name: 'Alpha'),
      );
    });

    test('rejects a name of only whitespace', () async {
      await expectLater(
        repository.renameList('list-a', '   '),
        throwsLimit(ShoppingListLimit.listNameEmpty),
      );

      expect(await harness.readCommands(), isEmpty);
    });

    test('does nothing for a list that does not exist locally', () async {
      await repository.renameList('missing', 'Beta');

      expect(await harness.readCommands(), isEmpty);
    });
  });

  group('deleteList', () {
    Future<List<ShoppingListItemRow>> readItemRows() =>
        harness.database.select(harness.database.shoppingListItems).get();

    test('removes a list created on this device and queues a delete', () async {
      await harness.completeFirstRound();
      final listId = await repository.createList('Groceries');

      await repository.deleteList(listId);

      expect((await harness.readCommands()).last.kind, 'delete');
      expect(await readListRows(), isEmpty);
      expect(await harness.readScopeIds(), isNot(contains(listId)));
    });

    test('removes an own server list with its items and its scope', () async {
      await harness.completeFirstRound(
        scopes: [
          listBlock('list-a', 'Alpha', items: [itemRecord('item-1')]),
        ],
      );

      await repository.deleteList('list-a');

      final command = (await harness.readCommands()).single;
      expect(command.kind, 'delete');
      expect(command.dataType, 'shoppingList');
      expect(command.scopeId, 'list-a');
      expect(command.recordId, 'list-a');
      expect(await readListRows(), isEmpty);
      expect(await readItemRows(), isEmpty);
      expect(await harness.readScopeIds(), isNot(contains('list-a')));
    });

    test('without the right to write removes an own list and queues only its '
        'delete', () async {
      await harness.completeFirstRound(
        records: [accountStatusRecord(readOnlyStatus)],
        scopes: [
          listBlock('list-a', 'Alpha', items: [itemRecord('item-1')]),
        ],
      );

      await repository.deleteList('list-a');

      final command = (await harness.readCommands()).single;
      expect((command.kind, command.recordId), ('delete', 'list-a'));
      expect(await readListRows(), isEmpty);
      expect(await readItemRows(), isEmpty);
    });

    test('does nothing for a list that does not exist locally', () async {
      await harness.completeFirstRound();

      await repository.deleteList('missing');

      expect(await harness.readCommands(), isEmpty);
    });

    test('throws for a list the account is only a member of and keeps '
        'everything', () async {
      await harness.completeFirstRound(
        scopes: [
          listBlock(
            'shared',
            'Shared',
            ownRole: 'member',
            items: [itemRecord('item-1')],
          ),
        ],
      );

      await expectLater(
        repository.deleteList('shared'),
        throwsA(isA<ShoppingListNotOwnedException>()),
      );

      expect(await harness.readCommands(), isEmpty);
      expect(await repository.watchList('shared').first, isNotNull);
      expect((await repository.watchLists().first).single.openItemCount, 1);
      expect(await harness.readScopeIds(), contains('shared'));
    });
  });
}
