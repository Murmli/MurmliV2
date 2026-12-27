import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;
import 'shopping_item_entry_provider_test.dart'
    show
        HeldShoppingItemParser,
        entryOf,
        pendingOf,
        readCreatedFields,
        startEntryHarness;

List<NewShoppingItem> single(String name) => [
  NewShoppingItem(name: name, category: MarketCategory.miscellaneous),
];

void main() {
  test('parses the second input only after the first one was written and '
      'keeps the input order', () async {
    final parser = HeldShoppingItemParser();
    final harness = await startEntryHarness(parser);
    final entry = entryOf(harness);

    final first = entry.submit(listId: 'list-a', text: 'Apfel');
    final second = entry.submit(listId: 'list-a', text: 'Birne');
    await pumpEventQueue();
    expect([for (final call in parser.calls) call.text], ['Apfel']);

    parser.complete(0, single('Apfel'));
    await first;
    await pumpEventQueue();
    expect([for (final call in parser.calls) call.text], ['Apfel', 'Birne']);
    expect(await readCreatedFields(harness), hasLength(1));

    parser.complete(1, single('Birne'));
    await second;
    expect(
      [for (final fields in await readCreatedFields(harness)) fields['name']],
      ['Apfel', 'Birne'],
    );
  });

  test(
    'writes into the list typed into after another list was opened',
    () async {
      final parser = HeldShoppingItemParser();
      final harness = await startEntryHarness(
        parser,
        scopes: [listBlock('list-b', 'Beta')],
      );
      harness.container.listen(openedShoppingListProvider, (_, _) {});
      await pumpEventQueue();

      final result = entryOf(harness).submit(listId: 'list-a', text: 'Apfel');
      await pumpEventQueue();
      harness.container
          .read(openedShoppingListProvider.notifier)
          .open('list-b');
      expect(
        harness.container.read(openedShoppingListProvider).listId,
        'list-b',
      );
      parser.complete(0, single('Apfel'));

      expect(await result, const ShoppingWriteResult.written());
      final command = (await harness.readCommands()).single;
      expect(command.scopeId, 'list-a');
    },
  );

  test('whenWritten waits for all input into the list, also for input that '
      'comes meanwhile', () async {
    final parser = HeldShoppingItemParser();
    final harness = await startEntryHarness(parser);
    final entry = entryOf(harness);
    await entry.whenWritten('list-a');
    final first = entry.submit(listId: 'list-a', text: 'Apfel');
    var isWritten = false;
    final written = entry.whenWritten('list-a').then((_) => isWritten = true);

    unawaited(entry.submit(listId: 'list-a', text: 'Birne'));
    await pumpEventQueue();
    parser.complete(0, single('Apfel'));
    await first;
    await pumpEventQueue();
    expect(isWritten, isFalse);

    parser.complete(1, single('Birne'));
    await written;

    expect(await readCreatedFields(harness), hasLength(2));
  });

  test('returns listUnavailable when the list typed into was deleted while '
      'parsing', () async {
    final parser = HeldShoppingItemParser();
    final harness = await startEntryHarness(parser);

    final result = entryOf(harness).submit(listId: 'list-a', text: 'Apfel');
    await pumpEventQueue();
    await harness.container
        .read(openedShoppingListProvider.notifier)
        .deleteList('list-a');
    parser.complete(0, single('Apfel'));

    expect(await result, const ShoppingWriteResult.listUnavailable());
    expect(pendingOf(harness), isEmpty);
  });

  test('drops running and queued input when the account changes and writes '
      'nothing into any account', () async {
    final parser = HeldShoppingItemParser();
    final harness = await startEntryHarness(parser);
    final entry = entryOf(harness);
    final running = entry.submit(listId: 'list-a', text: 'Apfel');
    final queued = entry.submit(listId: 'list-a', text: 'Birne');
    await pumpEventQueue();

    harness.container.read(signedInAccountProvider.notifier).state =
        const Account(id: 'other-account');
    await pumpEventQueue();
    expect(pendingOf(harness), isEmpty);
    parser.complete(0, single('Apfel'));

    expect(await running, const ShoppingWriteResult.notReady());
    expect(await queued, const ShoppingWriteResult.notReady());
    expect(parser.calls, hasLength(1));
    expect(pendingOf(harness), isEmpty);
    await harness.completeFirstRound(scopes: [listBlock('list-a', 'Alpha')]);
    expect(await harness.readCommands(), isEmpty);
  });
}
