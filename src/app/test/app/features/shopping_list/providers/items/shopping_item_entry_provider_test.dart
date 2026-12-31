import 'dart:convert';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/localization/effective_language_code_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_entry_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/screen/collapsed_shopping_categories_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/items/drift_shopping_item_repository_test.dart'
    show serverItem;
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

Future<SyncTestHarness> startEntryHarness({
  String language = 'de',
  List<Object?>? scopes,
  Map<String, Object> storedPreferences = const {},
}) async {
  final harness = await SyncTestHarness.start(
    dataTypes: const [ShoppingListDataType(), ShoppingListItemDataType()],
    storedPreferences: storedPreferences,
    overrides: [effectiveLanguageCodeProvider.overrideWithValue(language)],
  );
  await harness.completeFirstRound(
    scopes: scopes ?? [listBlock('list-a', 'Alpha')],
  );
  return harness;
}

ShoppingItemEntry entryOf(SyncTestHarness harness) =>
    harness.container.read(shoppingItemEntryProvider);

Future<List<Map<String, Object?>>> readCreatedFields(
  SyncTestHarness harness,
) async => [
  for (final command in await harness.readCommands())
    jsonDecode(command.fields!) as Map<String, Object?>,
];

void main() {
  test('submit adds the text as one raw miscellaneous item without a '
      'request', () async {
    final harness = await startEntryHarness();

    final result = await entryOf(harness)
        .submit(listId: 'list-a', text: '  bananen, brot und tomaten ');

    expect(result, const ShoppingWriteResult.written());
    expect(harness.server.requests, hasLength(1));
    expect(await readCreatedFields(harness), [
      {
        'name': 'bananen, brot und tomaten',
        'quantity': null,
        'unit': null,
        'category': 'miscellaneous',
        'checked': false,
        'language': 'de',
        'freeText': true,
      },
    ]);
    final item =
        (await harness.container
                .read(shoppingItemRepositoryProvider)
                .watchItems('list-a')
                .first)
            .single;
    expect(item.name, 'bananen, brot und tomaten');
    expect(item.category, MarketCategory.miscellaneous);
    expect(item.quantity, isNull);
    expect(item.aiPending, isFalse);
  });

  test('submit writes the language of the app', () async {
    final harness = await startEntryHarness(language: 'en');

    await entryOf(harness).submit(listId: 'list-a', text: 'Milk');

    expect((await readCreatedFields(harness)).single['language'], 'en');
  });

  test('submit returns null for whitespace and writes nothing', () async {
    final harness = await startEntryHarness();

    final result = await entryOf(harness)
        .submit(listId: 'list-a', text: ' \t\n ');

    expect(result, isNull);
    expect(await harness.readCommands(), isEmpty);
  });

  test('submit accepts 256 units and 128 emoji and returns itemNameTooLong for '
      '257 units', () async {
    final harness = await startEntryHarness();
    final entry = entryOf(harness);

    expect(
      [
        for (final text in ['a' * 256, '\u{1F34E}' * 128, ' ${'a' * 257} '])
          await entry.submit(listId: 'list-a', text: text),
      ],
      const [
        ShoppingWriteResult.written(),
        ShoppingWriteResult.written(),
        ShoppingWriteResult.limitExceeded(ShoppingListLimit.itemNameTooLong),
      ],
    );
    expect(await harness.readCommands(), hasLength(2));
  });

  test('submit into a full list returns itemsPerList and writes '
      'nothing', () async {
    final harness = await startEntryHarness(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          items: [
            for (var index = 0; index < 1000; index++)
              serverItem('item-$index'),
          ],
        ),
      ],
    );

    final result = await entryOf(harness)
        .submit(listId: 'list-a', text: 'Milch');

    expect(
      result,
      const ShoppingWriteResult.limitExceeded(ShoppingListLimit.itemsPerList),
    );
    expect(await harness.readCommands(), isEmpty);
  });

  test('two texts submitted right after each other are queued in their '
      'order', () async {
    final harness = await startEntryHarness();
    final entry = entryOf(harness);

    await Future.wait([
      entry.submit(listId: 'list-a', text: 'Apfel'),
      entry.submit(listId: 'list-a', text: 'Birne'),
    ]);

    expect(
      [for (final fields in await readCreatedFields(harness)) fields['name']],
      ['Apfel', 'Birne'],
    );
  });

  test('submit expands the category Verschiedenes only after it wrote the '
      'item', () async {
    final harness = await startEntryHarness(
      storedPreferences: {
        PreferenceKeys.shoppingListCollapsedCategories: [
          'miscellaneous',
          'dairy',
        ],
      },
    );
    Set<MarketCategory> collapsedCategories() =>
        harness.container.read(collapsedShoppingCategoriesProvider);

    await entryOf(harness).submit(listId: 'missing', text: 'Milch');
    expect(collapsedCategories(), {
      MarketCategory.miscellaneous,
      MarketCategory.dairy,
    });

    await entryOf(harness).submit(listId: 'list-a', text: 'Milch');
    expect(collapsedCategories(), {MarketCategory.dairy});
  });

  test('submit writes into the list typed into although another list is '
      'opened', () async {
    final harness = await startEntryHarness(
      scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
    );
    harness.container.listen(openedShoppingListProvider, (_, _) {});
    await pumpEventQueue();

    final result = entryOf(harness).submit(listId: 'list-a', text: 'Apfel');
    harness.container.read(openedShoppingListProvider.notifier).open('list-b');

    expect(await result, const ShoppingWriteResult.written());
    expect((await harness.readCommands()).single.scopeId, 'list-a');
  });

  test('submit returns listUnavailable for a deleted list', () async {
    final harness = await startEntryHarness();
    await harness.container
        .read(openedShoppingListProvider.notifier)
        .deleteList('list-a');

    final result = await entryOf(harness)
        .submit(listId: 'list-a', text: 'Apfel');

    expect(result, const ShoppingWriteResult.listUnavailable());
  });

  test('submit after the account changed returns notReady and writes nothing '
      'into any account', () async {
    final harness = await startEntryHarness();
    harness.container.read(signedInAccountProvider.notifier).state =
        const Account(id: 'other-account');

    final result = await entryOf(harness)
        .submit(listId: 'list-a', text: 'Apfel');

    expect(result, const ShoppingWriteResult.notReady());
    await pumpEventQueue();
    await harness.completeFirstRound(scopes: [listBlock('list-a', 'Alpha')]);
    expect(await harness.readCommands(), isEmpty);
  });

  test('the text is in no log entry, neither after it was sent nor after it '
      'was refused by the app or the server', () async {
    final harness = await startEntryHarness();
    final entry = entryOf(harness);
    const text = 'Geheimnis';

    await entry.submit(listId: 'list-a', text: text);
    harness.answerApplyingAll(token: 'second-token');
    await harness.core.runRound();
    await entry.submit(listId: 'missing', text: text);
    await entry.submit(listId: 'list-a', text: text * 40);
    await entry.submit(listId: 'list-a', text: text);
    harness.server.answer(
      (requestBody) => harness.response(
        token: 'third-token',
        results: [
          for (final commandId in sentCommandIds(requestBody))
            commandResult(commandId, 'rejected', reason: 'invalid'),
        ],
      ),
    );
    await harness.core.runRound();

    expect(await harness.readCommands(), isEmpty);
    final history = harness.container.read(talkerProvider).history;
    expect(history, isNotEmpty);
    expect([
      for (final entry in history) entry.generateTextMessage(),
    ], everyElement(isNot(contains(text))));
  });
}
