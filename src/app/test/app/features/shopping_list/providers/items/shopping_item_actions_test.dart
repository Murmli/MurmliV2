import 'dart:convert';

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/recipe_link.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:app/app/features/shopping_list/models/writing/held_shopping_write.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_actions_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/items/drift_shopping_item_repository_test.dart'
    show draft, serverItem;
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;
import '../screen/shopping_list_screen_state_provider_test.dart'
    show startHarness;

void main() {
  late SyncTestHarness harness;
  late ShoppingItemActions actions;

  setUp(() async {
    harness = await startHarness();
    actions = harness.container.read(shoppingItemActionsProvider);
  });

  Future<void> completeFirstRoundWithItems() async {
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          items: [serverItem('item-1'), serverItem('item-2')],
        ),
      ],
    );
    await pumpEventQueue();
  }

  Future<List<ShoppingItem>> readItems() => harness.container
      .read(shoppingItemRepositoryProvider)
      .watchItems('list-a')
      .first;

  group('setChecked', () {
    test('queues the checked command and returns written', () async {
      await completeFirstRoundWithItems();

      final result = await actions.setChecked('item-1', checked: true);

      expect(result, const ShoppingWriteResult.written());
      final command = (await harness.readCommands()).single;
      expect(command.recordId, 'item-1');
      expect(jsonDecode(command.fields!), {'checked': true});
    });

    test('before the first sync returns notReady and writes nothing', () async {
      final result = await actions.setChecked('item-1', checked: true);

      expect(result, const ShoppingWriteResult.notReady());
      expect(await harness.readCommands(), isEmpty);
    });
  });

  group('update', () {
    Future<ShoppingWriteResult> updateFirstItem(String name) async {
      final original =
          (await harness.container
                  .read(shoppingItemRepositoryProvider)
                  .watchItems('list-a')
                  .first)
              .firstWhere((item) => item.id == 'item-1');
      return actions.update(
        original,
        ShoppingItemEdit(
          name: name,
          quantity: null,
          unitKey: null,
          category: MarketCategory.dairy,
        ),
      );
    }

    test('queues the changed name and returns written', () async {
      await completeFirstRoundWithItems();

      final result = await updateFirstItem('Oat milk');

      expect(result, const ShoppingWriteResult.written());
      final command = (await harness.readCommands()).single;
      expect(command.recordId, 'item-1');
      expect(jsonDecode(command.fields!), containsPair('name', 'Oat milk'));
    });

    test('with a name of 257 UTF-16 units returns itemNameTooLong and queues '
        'nothing', () async {
      await completeFirstRoundWithItems();

      final result = await updateFirstItem('x' * 257);

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(
          ShoppingListLimit.itemNameTooLong,
        ),
      );
      expect(await harness.readCommands(), isEmpty);
    });
  });

  group('restore', () {
    test('creates every item under a new id with its values and keeps the '
        'recipe link', () async {
      await harness.completeFirstRound(
        scopes: [
          listBlock(
            'list-a',
            'Alpha',
            items: [
              serverItem('item-1', quantity: 2, unit: 'liter', checked: true),
              serverItem('item-2', name: 'Bread', category: 'bakery'),
            ],
          ),
        ],
      );
      await pumpEventQueue();
      final deleted = await readItems();
      await actions.delete(['item-1', 'item-2']);
      final linked = [
        deleted.first.copyWith(
          recipeLink: const RecipeLink(recipeId: 'r', recipeName: 'Soup'),
        ),
        deleted.last,
      ];

      final result = await actions.restore(linked);

      expect(result, const ShoppingWriteResult.written());
      final creates = [
        for (final command in await harness.readCommands())
          if (command.kind == 'create') command,
      ];
      expect(
        [for (final command in creates) jsonDecode(command.fields!)],
        [
          {
            'name': 'Milk',
            'quantity': 2,
            'unit': 'liter',
            'category': 'dairy',
            'checked': true,
            'language': 'en',
          },
          {
            'name': 'Bread',
            'quantity': null,
            'unit': null,
            'category': 'bakery',
            'checked': false,
            'language': 'en',
          },
        ],
      );
      final restored = await readItems();
      expect(
        {for (final item in restored) item.id},
        {for (final command in creates) command.recordId},
      );
      expect({
        for (final item in restored) item.id,
      }, isNot(anyOf(contains('item-1'), contains('item-2'))));
      expect(
        {for (final item in restored) item.name: item.recipeLink},
        {
          'Milk': const RecipeLink(recipeId: 'r', recipeName: 'Soup'),
          'Bread': null,
        },
      );
    });

    test('that would exceed the items per list returns itemsPerList and '
        'creates none of them', () async {
      await harness.completeFirstRound(
        scopes: [
          listBlock(
            'list-a',
            'Alpha',
            items: [
              for (var index = 0; index < 999; index++)
                serverItem('item-$index'),
            ],
          ),
        ],
      );
      await pumpEventQueue();
      final item = (await readItems()).first;

      final result = await actions.restore([
        item.copyWith(id: 'deleted-1'),
        item.copyWith(id: 'deleted-2'),
      ]);

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(ShoppingListLimit.itemsPerList),
      );
      expect(await harness.readCommands(), isEmpty);
    });

    test('into a list that no longer exists returns listUnavailable and '
        'writes nothing', () async {
      await completeFirstRoundWithItems();
      final item = (await readItems()).first.copyWith(listId: 'missing');

      final result = await actions.restore([item]);

      expect(result, const ShoppingWriteResult.listUnavailable());
      expect(await harness.readCommands(), isEmpty);
    });

    test('after the server rejected one of two held deletions creates only the '
        'item that is gone', () async {
      const hold = Duration(seconds: 5);
      await completeFirstRoundWithItems();
      final deletedItems = await readItems();
      final deletion = (await actions.delete([
        'item-1',
        'item-2',
      ], hold: hold) as ShoppingWritten).held!;
      final [rejectedDeletion, appliedDeletion] = deletion.commandIds;
      harness.now = harness.now.add(hold);
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          results: [
            commandResult(rejectedDeletion, 'rejected', reason: 'tooOld'),
            commandResult(appliedDeletion, 'applied'),
          ],
          scopes: [
            scopeBlock(
              'list-a',
              kind: 'shoppingList',
              records: [serverItem('item-1', name: 'Oat milk')],
            ),
          ],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);
      expect(
        sentCommandIds(harness.server.requestBodies.last),
        deletion.commandIds,
      );

      final result = await actions.restore(
        deletedItems,
        heldDeletion: deletion,
      );

      expect(result, const ShoppingWriteResult.written());
      final items = await readItems();
      expect([
        for (final item in items) item.name,
      ], unorderedEquals(['Oat milk', 'Milk']));
      expect(items.singleWhere((item) => item.id == 'item-1').name, 'Oat milk');
      final creation = (await harness.readCommands()).single;
      expect(creation.kind, 'create');
      expect(creation.recordId, isNot('item-2'));
    });
  });

  group('delete', () {
    Future<void> completeFirstRoundWithCheckedItems() async {
      await harness.completeFirstRound(
        scopes: [
          listBlock(
            'list-a',
            'Alpha',
            items: [
              serverItem('item-1'),
              serverItem('item-3', checked: true),
              serverItem('item-4', checked: true),
            ],
          ),
        ],
      );
      await pumpEventQueue();
    }

    test('queues one delete command per known id', () async {
      await completeFirstRoundWithItems();

      final result = await actions.delete(['item-1', 'item-2']);

      expect(result, const ShoppingWriteResult.written());
      final commands = await harness.readCommands();
      expect(
        [for (final command in commands) command.kind],
        ['delete', 'delete'],
      );
      expect(
        {for (final command in commands) command.recordId},
        {'item-1', 'item-2'},
      );
    });

    test('before the first sync returns notReady and writes nothing', () async {
      final result = await actions.delete(['item-1']);

      expect(result, const ShoppingWriteResult.notReady());
      expect(await harness.readCommands(), isEmpty);
    });

    test('deleting the checked items skips an item the server removed in '
        'between', () async {
      await completeFirstRoundWithCheckedItems();
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          scopes: [
            scopeBlock(
              'list-a',
              kind: 'shoppingList',
              deletedRecords: [
                {'dataType': 'shoppingListItem', 'id': 'item-3'},
              ],
            ),
          ],
        ),
      );
      await harness.core.runRound();
      await pumpEventQueue();

      final result = await actions.deleteChecked(['item-3', 'item-4']);

      expect(result, const ShoppingWriteResult.written());
      final commands = await harness.readCommands();
      expect([for (final command in commands) command.kind], ['delete']);
      expect(commands.single.recordId, 'item-4');
    });

    test('deleting the checked items keeps an item unchecked after its id was '
        'read', () async {
      await completeFirstRoundWithCheckedItems();
      await actions.setChecked('item-3', checked: false);
      await pumpEventQueue();

      final result = await actions.deleteChecked(['item-3', 'item-4']);

      expect(result, const ShoppingWriteResult.written());
      final commands = await harness.readCommands();
      expect(
        [
          for (final command in commands)
            if (command.kind == 'delete') command.recordId,
        ],
        ['item-4'],
      );
      expect(
        {for (final item in await readItems()) item.id},
        {'item-1', 'item-3'},
      );
    });
  });

  group('held writes', () {
    const deletionHold = Duration(seconds: 5);

    HeldShoppingWrite heldOf(ShoppingWriteResult result) =>
        (result as ShoppingWritten).held!;

    Future<List<String>> runRoundAfter(Duration hold) async {
      harness
        ..now = harness.now.add(hold)
        ..answerApplyingAll(token: 'next-token');
      await harness.core.runRound();
      return sentCommandIds(harness.server.requestBodies.last);
    }

    Future<List<String>> runRoundWithForeignChange(
      Map<String, Object?> changedItem,
    ) async {
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          scopes: [
            scopeBlock('list-a', kind: 'shoppingList', records: [changedItem]),
          ],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);
      await pumpEventQueue();
      return sentCommandIds(harness.server.requestBodies.last);
    }

    setUp(completeFirstRoundWithItems);

    test('unchecking within the hold of a check takes it back, so the server '
        'never receives a command', () async {
      final before = (await readItems()).first;
      final check = heldOf(await actions.checkHeld('item-1'));

      final result = await actions.uncheck('item-1', heldCheck: check);
      final sentAfterHold = await runRoundAfter(const Duration(seconds: 3));

      expect(result, const ShoppingWriteResult.written());
      expect((await readItems()).first, before);
      expect(sentAfterHold, isEmpty);
    });

    test(
      'unchecking after the check was sent unchecks with a new command',
      () async {
        final check = heldOf(await actions.checkHeld('item-1'));
        final sentCheck = await runRoundAfter(const Duration(seconds: 3));

        final result = await actions.uncheck('item-1', heldCheck: check);

        expect(sentCheck, check.commandIds);
        expect(result, const ShoppingWriteResult.written());
        final command = (await harness.readCommands()).single;
        expect(jsonDecode(command.fields!), {'checked': false});
        expect((await readItems()).first.checked, isFalse);
      },
    );

    test('restoring within the hold of a deletion takes it back and brings the '
        'item back with its id and recipe link', () async {
      const link = RecipeLink(recipeId: 'recipe', recipeName: 'Soup');
      final [itemId] = await harness.container
          .read(shoppingItemRepositoryProvider)
          .addItems('list-a', [
            draft('Flour', recipeLink: link),
          ], language: 'en');
      await runRoundAfter(Duration.zero);
      final linked = (await readItems()).singleWhere(
        (item) => item.id == itemId,
      );
      final deletion = heldOf(
        await actions.delete([itemId], hold: deletionHold),
      );

      final result = await actions.restore([linked], heldDeletion: deletion);
      final sentAfterHold = await runRoundAfter(deletionHold);

      expect(result, const ShoppingWriteResult.written());
      expect(
        (await readItems()).singleWhere((item) => item.id == itemId),
        linked,
      );
      expect(sentAfterHold, isEmpty);
    });

    test('restoring after the deletion was sent creates the item again under '
        'a new id', () async {
      final deleted = (await readItems()).first;
      final deletion = heldOf(
        await actions.delete([deleted.id], hold: deletionHold),
      );
      final sentDeletion = await runRoundAfter(deletionHold);

      final result = await actions.restore([deleted], heldDeletion: deletion);

      expect(sentDeletion, deletion.commandIds);
      expect(result, const ShoppingWriteResult.written());
      final command = (await harness.readCommands()).single;
      expect(command.kind, 'create');
      expect(command.recordId, isNot(deleted.id));
      expect(
        {for (final item in await readItems()) item.id},
        {'item-2', command.recordId},
      );
    });

    test('restoring within the hold of a deletion after another device renamed '
        'the item brings the item back with the new name', () async {
      final deleted = (await readItems()).singleWhere(
        (item) => item.id == 'item-1',
      );
      final deletion = heldOf(
        await actions.delete([deleted.id], hold: deletionHold),
      );
      final sentDuringHold = await runRoundWithForeignChange(
        serverItem('item-1', name: 'Oat milk', createdAt: 2),
      );
      expect(sentDuringHold, isEmpty);

      final result = await actions.restore([deleted], heldDeletion: deletion);

      expect(result, const ShoppingWriteResult.written());
      expect(await harness.readCommands(), isEmpty);
      final restored = (await readItems()).singleWhere(
        (item) => item.id == 'item-1',
      );
      expect(restored.name, 'Oat milk');
    });

    test('unchecking within the hold of a check after another device checked '
        'the item unchecks with a new command', () async {
      final check = heldOf(await actions.checkHeld('item-1'));
      final sentDuringHold = await runRoundWithForeignChange(
        serverItem('item-1', checked: true, createdAt: 2),
      );
      expect(sentDuringHold, isEmpty);

      final result = await actions.uncheck('item-1', heldCheck: check);

      expect(result, const ShoppingWriteResult.written());
      final unchecked = (await readItems()).singleWhere(
        (item) => item.id == 'item-1',
      );
      expect(unchecked.checked, isFalse);
      final commands = await harness.readCommands();
      expect(
        [for (final command in commands) command.recordId],
        ['item-1', 'item-1'],
      );
      expect(jsonDecode(commands.last.fields!), {'checked': false});
    });

    test('restoring within the hold of a deletion after another device deleted '
        'the item as well creates it again under a new id', () async {
      final deleted = (await readItems()).singleWhere(
        (item) => item.id == 'item-1',
      );
      final deletion = heldOf(
        await actions.delete([deleted.id], hold: deletionHold),
      );
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          scopes: [
            scopeBlock(
              'list-a',
              kind: 'shoppingList',
              deletedRecords: [
                {'dataType': 'shoppingListItem', 'id': 'item-1'},
              ],
            ),
          ],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);

      final result = await actions.restore([deleted], heldDeletion: deletion);

      expect(result, const ShoppingWriteResult.written());
      final [heldDelete, creation] = await harness.readCommands();
      expect([heldDelete.id], deletion.commandIds);
      expect(creation.kind, 'create');
      expect(creation.recordId, isNot('item-1'));
      final items = await readItems();
      expect(
        {for (final item in items) item.id},
        {'item-2', creation.recordId},
      );
      final restored = items.singleWhere(
        (item) => item.id == creation.recordId,
      );
      expect(restored.name, deleted.name);
      expect(restored.quantity, deleted.quantity);
      expect(restored.unitKey, deleted.unitKey);
      expect(restored.category, deleted.category);
      expect(restored.checked, deleted.checked);
    });

    test('restoring joined deletions after another device deleted one item and '
        'renamed the other creates only the deleted one again', () async {
      final [first, second] = await readItems();
      final firstDeletion = heldOf(
        await actions.delete([first.id], hold: deletionHold),
      );
      final secondDeletion = heldOf(
        await actions.delete([second.id], hold: deletionHold),
      );
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          scopes: [
            scopeBlock(
              'list-a',
              kind: 'shoppingList',
              records: [serverItem(second.id, name: 'Oat milk')],
              deletedRecords: [
                {'dataType': 'shoppingListItem', 'id': first.id},
              ],
            ),
          ],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);

      final result = await actions.restore([
        first,
        second,
      ], heldDeletion: firstDeletion.join(secondDeletion));

      expect(result, const ShoppingWriteResult.written());
      final commands = await harness.readCommands();
      expect(
        [for (final command in commands) command.kind],
        ['delete', 'create'],
      );
      final [heldDelete, creation] = commands;
      expect([heldDelete.id], firstDeletion.commandIds);
      expect(creation.recordId, isNot(first.id));
      expect(
        {for (final item in await readItems()) item.id: item.name},
        {second.id: 'Oat milk', creation.recordId: first.name},
      );
    });
  });
}
