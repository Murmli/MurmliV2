import 'dart:convert';

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:app/app/features/shopping_list/models/writing/held_shopping_write.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_actions_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_entry_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/items/drift_shopping_item_repository_test.dart'
    show serverItem;
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;
import '../screen/shopping_list_screen_state_provider_test.dart'
    show startHarness;

void main() {
  const deletionHold = Duration(seconds: 5);
  late SyncTestHarness harness;
  late ShoppingItemActions actions;

  setUp(() async {
    harness = await startHarness();
    actions = harness.container.read(shoppingItemActionsProvider);
  });

  Future<void> startWithItems(List<Object?> items) => harness
      .completeFirstRound(scopes: [listBlock('list-a', 'Alpha', items: items)]);

  Future<List<ShoppingItem>> readItems() => harness.container
      .read(shoppingItemRepositoryProvider)
      .watchItems('list-a')
      .first;

  Future<ShoppingItem> readItem(String itemId) async =>
      (await readItems()).singleWhere((item) => item.id == itemId);

  Future<ShoppingItem> enter(String text) async {
    await harness.container
        .read(shoppingItemEntryProvider)
        .submit(listId: 'list-a', text: text);
    return (await readItems()).singleWhere((item) => item.name == text);
  }

  Future<HeldShoppingWrite> deleteHeld(List<String> itemIds) async =>
      (await actions.delete(
        itemIds,
        hold: deletionHold,
      ) as ShoppingWritten).held!;

  Future<void> undo(HeldShoppingWrite deletion) async => expect(
    await actions.restore(deletion.itemsBefore, heldDeletion: deletion),
    const ShoppingWriteResult.written(),
  );

  Future<List<String>> runRound() async {
    harness.answerApplyingAll(token: 'next-token');
    await harness.core.runRound();
    return sentCommandIds(harness.server.requestBodies.last);
  }

  Future<Map<String, Object?>> readLastFields() async {
    final command = (await harness.readCommands()).last;
    expect(command.kind, 'create');
    return jsonDecode(command.fields!) as Map<String, Object?>;
  }

  group('deleting', () {
    test('an item the AI has not refined yet is sent at once, and the undo '
        'creates it anew as a raw item', () async {
      await startWithItems([serverItem('raw', aiPending: true)]);
      final announced = expectLater(
        harness.core.commandsQueued,
        emitsInOrder([null, null]),
      );

      final deletion = await deleteHeld(['raw']);
      final sent = await runRound();
      await undo(deletion);

      await announced;
      expect(sent, deletion.commandIds);
      final fields = await readLastFields();
      expect(fields, containsPair('freeText', true));
      expect(fields, isNot(contains('aiPending')));
      expect((await readItems()).single.id, isNot('raw'));
      expect((await readItems()).single.aiPending, isFalse);
    });

    test('an entry that was never sent goes out together with its '
        'creation', () async {
      await startWithItems(const []);
      final item = await enter('bananen, brot');
      final [creation] = await harness.readCommands();

      final deletion = await deleteHeld([item.id]);

      expect(await runRound(), [creation.id, ...deletion.commandIds]);
    });

    test('a raw item with a waiting rename is sent at once, and the undo '
        'creates a normal item', () async {
      await startWithItems([serverItem('raw', aiPending: true)]);
      await actions.update(
        await readItem('raw'),
        const ShoppingItemEdit(
          name: 'Oat milk',
          quantity: null,
          unitKey: null,
          category: MarketCategory.dairy,
        ),
      );
      final [rename] = await harness.readCommands();

      final deletion = await deleteHeld(['raw']);
      expect(await runRound(), [rename.id, ...deletion.commandIds]);
      await undo(deletion);

      expect(await readLastFields(), isNot(contains('freeText')));
    });

    test('a raw item reopened after another device changed it does not wait '
        'behind its held check', () async {
      await startWithItems([serverItem('raw', aiPending: true)]);
      final check = (await actions.checkHeld('raw') as ShoppingWritten).held!;
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          scopes: [
            scopeBlock(
              'list-a',
              kind: 'shoppingList',
              records: [serverItem('raw', aiPending: true, changedAt: 2)],
            ),
          ],
        ),
      );
      await harness.core.runRound();
      await actions.uncheck('raw', heldCheck: check);
      expect((await readItem('raw')).checked, isFalse);

      final deletion = await deleteHeld(['raw']);

      final commands = await harness.readCommands();
      expect(commands, hasLength(3));
      expect(commands.last.id, deletion.commandIds.single);
      expect(await runRound(), [for (final command in commands) command.id]);
    });

    for (final (description, item) in [
      ('a normal item', serverItem('item')),
      (
        'a checked raw item',
        serverItem('item', aiPending: true, checked: true),
      ),
    ]) {
      test('$description stays held back, and the undo takes it '
          'back', () async {
        await startWithItems([item]);
        final before = await readItem('item');

        final deletion = await deleteHeld(['item']);
        expect(await runRound(), isEmpty);
        await undo(deletion);

        expect(await harness.readCommands(), isEmpty);
        expect((await readItems()).single, before);
      });
    }

    test('a raw and a normal item one after the other sends only the raw one, '
        'and one undo brings both back', () async {
      await startWithItems([
        serverItem('normal', name: 'Bread'),
        serverItem('raw', aiPending: true),
      ]);
      final normalDeletion = await deleteHeld(['normal']);
      final rawDeletion = await deleteHeld(['raw']);

      final sent = await runRound();
      await undo(normalDeletion.join(rawDeletion));

      expect(sent, rawDeletion.commandIds);
      final items = {for (final item in await readItems()) item.name: item.id};
      expect(items.keys, unorderedEquals(['Bread', 'Milk']));
      expect(items['Bread'], 'normal');
      expect(items['Milk'], isNot('raw'));
      expect(await harness.readCommands(), hasLength(1));
      expect(await readLastFields(), containsPair('freeText', true));
    });

    test('a raw item extends the hold of an earlier deletion, so one undo '
        'still takes that one back', () async {
      await startWithItems([
        serverItem('normal', name: 'Bread'),
        serverItem('raw', aiPending: true),
      ]);
      final normalDeletion = await deleteHeld(['normal']);
      harness.now = harness.now.add(const Duration(seconds: 4));
      final rawDeletion = await deleteHeld(['raw']);
      harness.now = harness.now.add(const Duration(seconds: 4));

      expect(await runRound(), rawDeletion.commandIds);
      await undo(normalDeletion.join(rawDeletion));

      final items = {for (final item in await readItems()) item.name: item.id};
      expect(items.keys, unorderedEquals(['Bread', 'Milk']));
      expect(items['Bread'], 'normal');
    });

    test('a raw item whose held check the server does not know is sent at '
        'once with the check, and the undo creates it as a raw and checked '
        'item', () async {
      await startWithItems([serverItem('raw', aiPending: true)]);
      final check = (await actions.checkHeld('raw') as ShoppingWritten).held!;

      final deletion = await deleteHeld(['raw']);

      expect(await runRound(), [...check.commandIds, ...deletion.commandIds]);
      await undo(deletion);
      final fields = await readLastFields();
      expect(fields, containsPair('freeText', true));
      expect(fields, containsPair('checked', true));
    });

    for (final (description, checked) in [
      ('checked', [true]),
      ('reopened and checked again', [true, false, true]),
    ]) {
      test('an entry that was never sent and then $description is sent at '
          'once', () async {
        await startWithItems(const []);
        final item = await enter('bananen, brot');
        for (final value in checked) {
          await actions.setChecked(item.id, checked: value);
        }

        await deleteHeld([item.id]);

        final commands = await harness.readCommands();
        expect(commands, hasLength(checked.length + 2));
        expect(await runRound(), [for (final command in commands) command.id]);
      });
    }

    test('a raw item whose check the server has answered stays held '
        'back', () async {
      await startWithItems([serverItem('raw', aiPending: true)]);
      await actions.setChecked('raw', checked: true);
      expect(await runRound(), hasLength(1));

      await deleteHeld(['raw']);

      expect(await runRound(), isEmpty);
    });
  });

  group('undoing the deletion of an entry that was never sent', () {
    late ShoppingItem entry;

    setUp(() async {
      await startWithItems(const []);
      entry = await enter('bananen, brot');
    });

    test('creates it as a raw item again', () async {
      await undo(await deleteHeld([entry.id]));

      final fields = await readLastFields();
      expect(fields, containsPair('name', 'bananen, brot'));
      expect(fields, containsPair('freeText', true));
    });

    for (final (description, edit) in [
      (
        'name',
        const ShoppingItemEdit(
          name: 'Bananen',
          quantity: null,
          unitKey: null,
          category: MarketCategory.miscellaneous,
        ),
      ),
      (
        'quantity',
        const ShoppingItemEdit(
          name: 'bananen, brot',
          quantity: 2,
          unitKey: null,
          category: MarketCategory.miscellaneous,
        ),
      ),
      (
        'category',
        const ShoppingItemEdit(
          name: 'bananen, brot',
          quantity: null,
          unitKey: null,
          category: MarketCategory.fruits,
        ),
      ),
    ]) {
      test('creates a normal item when its $description was changed', () async {
        await actions.update(entry, edit);

        await undo(await deleteHeld([entry.id]));

        expect(await readLastFields(), isNot(contains('freeText')));
      });
    }

    test('creates it as a raw item when only its check mark was '
        'changed', () async {
      await actions.setChecked(entry.id, checked: true);
      await actions.setChecked(entry.id, checked: false);

      await undo(await deleteHeld([entry.id]));

      expect(await readLastFields(), containsPair('freeText', true));
    });
  });

  test('one deletion of a raw and a normal item holds only the normal one '
      'back, and undoing it after both were sent creates only the raw one as a '
      'raw item', () async {
    await startWithItems([
      serverItem('normal', name: 'Bread'),
      serverItem('raw', aiPending: true),
    ]);
    final deletion = await deleteHeld(['normal', 'raw']);
    final [normalDelete, rawDelete] = deletion.commandIds;
    expect(await runRound(), [rawDelete]);
    harness.now = harness.now.add(deletionHold);
    expect(await runRound(), [normalDelete]);

    await undo(deletion);

    final fieldsByName = {
      for (final command in await harness.readCommands())
        if (jsonDecode(command.fields!)
            case {'name': final String name} &&
                final Map<String, Object?> fields)
          name: fields,
    };
    expect(fieldsByName.keys, unorderedEquals(['Bread', 'Milk']));
    expect(fieldsByName['Bread'], isNot(contains('freeText')));
    expect(fieldsByName['Milk'], containsPair('freeText', true));
  });
}
