import 'dart:async';
import 'dart:convert';

import 'package:app/app/core/localization/effective_language_code_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/features/shopping_list/data/parser/mock_shopping_item_parser.dart';
import 'package:app/app/features/shopping_list/data/parser/shopping_item_parser.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/pending_shopping_entry.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_entry_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_parser_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/items/drift_shopping_item_repository_test.dart'
    show serverItem;
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

typedef ParserCall = ({String text, String language});

class RecordingShoppingItemParser implements ShoppingItemParser {
  RecordingShoppingItemParser([ShoppingItemParser? delegate])
    : _delegate =
          delegate ?? const MockShoppingItemParser(delay: Duration.zero);

  final ShoppingItemParser _delegate;
  final calls = <ParserCall>[];

  @override
  Future<List<NewShoppingItem>> parse(String text, {required String language}) {
    calls.add((text: text, language: language));
    return _delegate.parse(text, language: language);
  }
}

class ThrowingShoppingItemParser implements ShoppingItemParser {
  ThrowingShoppingItemParser(this._throwable);

  final Object _throwable;

  @override
  Future<List<NewShoppingItem>> parse(
    String text, {
    required String language,
  }) async => throw _throwable;
}

class FixedShoppingItemParser implements ShoppingItemParser {
  const FixedShoppingItemParser(this._items);

  final List<NewShoppingItem> _items;

  @override
  Future<List<NewShoppingItem>> parse(
    String text, {
    required String language,
  }) async => _items;
}

class HeldShoppingItemParser implements ShoppingItemParser {
  final calls = <ParserCall>[];
  final _completers = <Completer<List<NewShoppingItem>>>[];

  @override
  Future<List<NewShoppingItem>> parse(String text, {required String language}) {
    calls.add((text: text, language: language));
    final completer = Completer<List<NewShoppingItem>>();
    _completers.add(completer);
    return completer.future;
  }

  void complete(int callIndex, List<NewShoppingItem> items) =>
      _completers[callIndex].complete(items);
}

Future<SyncTestHarness> startEntryHarness(
  ShoppingItemParser parser, {
  String language = 'de',
  List<Object?>? scopes = const [],
}) async {
  final harness = await SyncTestHarness.start(
    dataTypes: const [ShoppingListDataType(), ShoppingListItemDataType()],
    overrides: [
      shoppingItemParserProvider.overrideWithValue(parser),
      effectiveLanguageCodeProvider.overrideWithValue(language),
    ],
  );
  if (scopes != null) {
    await harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Alpha'), ...scopes],
    );
  }
  return harness;
}

ShoppingItemEntry entryOf(SyncTestHarness harness) =>
    harness.container.read(shoppingItemEntryProvider.notifier);

List<PendingShoppingEntry> pendingOf(SyncTestHarness harness) =>
    harness.container.read(shoppingItemEntryProvider);

Future<List<Map<String, Object?>>> readCreatedFields(
  SyncTestHarness harness,
) async => [
  for (final command in await harness.readCommands())
    jsonDecode(command.fields!) as Map<String, Object?>,
];

void main() {
  group('submit checks the text', () {
    test('returns null for whitespace without a parser call, a pending entry '
        'or a write', () async {
      final parser = RecordingShoppingItemParser();
      final harness = await startEntryHarness(parser);

      final result = await entryOf(harness)
          .submit(listId: 'list-a', text: ' \t\n ');

      expect(result, isNull);
      expect(parser.calls, isEmpty);
      expect(pendingOf(harness), isEmpty);
      expect(await harness.readCommands(), isEmpty);
    });

    test('returns itemNameTooLong for 257 units without a parser call or a '
        'pending entry', () async {
      final parser = RecordingShoppingItemParser();
      final harness = await startEntryHarness(parser);

      final result = await entryOf(harness)
          .submit(listId: 'list-a', text: ' ${'a' * 257} ');

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(
          ShoppingListLimit.itemNameTooLong,
        ),
      );
      expect(parser.calls, isEmpty);
      expect(pendingOf(harness), isEmpty);
      expect(await harness.readCommands(), isEmpty);
    });

    test(
      'returns itemNameTooLong for 257 units before the first sync',
      () async {
        final parser = RecordingShoppingItemParser();
        final harness = await startEntryHarness(parser, scopes: null);

        final result = await entryOf(harness)
            .submit(listId: 'list-a', text: 'a' * 257);

        expect(
          result,
          const ShoppingWriteResult.limitExceeded(
            ShoppingListLimit.itemNameTooLong,
          ),
        );
        expect(parser.calls, isEmpty);
      },
    );

    test('passes 256 units and 128 emoji to the parser', () async {
      final parser = RecordingShoppingItemParser();
      final harness = await startEntryHarness(parser);
      final longText = 'a' * 256;
      final emojiText = '\u{1F34E}' * 128;

      final longResult = await entryOf(harness)
          .submit(listId: 'list-a', text: longText);
      final emojiResult = await entryOf(harness)
          .submit(listId: 'list-a', text: emojiText);

      expect(longResult, const ShoppingWriteResult.written());
      expect(emojiResult, const ShoppingWriteResult.written());
      expect(
        [for (final call in parser.calls) call.text],
        [longText, emojiText],
      );
    });
  });

  group('submit writes the parsed items', () {
    test('writes one item with quantity, unit and category in the language '
        'of the app', () async {
      final harness = await startEntryHarness(RecordingShoppingItemParser());

      final result = await entryOf(harness)
          .submit(listId: 'list-a', text: '2 Liter Milch');

      expect(result, const ShoppingWriteResult.written());
      expect(await readCreatedFields(harness), [
        {
          'name': 'Milch',
          'quantity': 2,
          'unit': 'liter',
          'category': 'dairy',
          'checked': false,
          'language': 'de',
        },
      ]);
    });

    test('writes the three items of a list in one round of commands', () async {
      final harness = await startEntryHarness(RecordingShoppingItemParser());

      await entryOf(harness)
          .submit(listId: 'list-a', text: 'Bananen, Brot und Tomaten');

      final fields = await readCreatedFields(harness);
      expect(
        [for (final item in fields) item['name']],
        ['Bananen', 'Brot', 'Tomaten'],
      );
    });

    test('writes an unknown text as one miscellaneous item', () async {
      final harness = await startEntryHarness(RecordingShoppingItemParser());

      await entryOf(harness)
          .submit(listId: 'list-a', text: '  Etwas Unbekanntes  ');

      final fields = await readCreatedFields(harness);
      expect(fields.single['name'], 'Etwas Unbekanntes');
      expect(fields.single['category'], 'miscellaneous');
    });

    test(
      'passes the language of the app to the parser and to the items',
      () async {
        final parser = RecordingShoppingItemParser();
        final harness = await startEntryHarness(parser, language: 'en');

        await entryOf(harness).submit(listId: 'list-a', text: '2 Liter Milch');

        expect(parser.calls.single.language, 'en');
        expect((await readCreatedFields(harness)).single['language'], 'en');
      },
    );

    test('sends quantities of the parser rounded to three decimals', () async {
      final harness = await startEntryHarness(
        const FixedShoppingItemParser([
          NewShoppingItem(
            name: 'Milk',
            category: MarketCategory.dairy,
            quantity: 1.23456,
            unit: MeasurementUnit.liter,
          ),
        ]),
      );

      await entryOf(harness).submit(listId: 'list-a', text: 'Milk');

      expect((await readCreatedFields(harness)).single['quantity'], 1.235);
    });
  });

  group('submit falls back to one miscellaneous item', () {
    test('when the parser throws, without the text in the log', () async {
      final harness = await startEntryHarness(
        ThrowingShoppingItemParser(const FormatException('cannot read Milch')),
      );
      final talker = harness.container.read(talkerProvider)..cleanHistory();

      final result = await entryOf(harness)
          .submit(listId: 'list-a', text: 'Milch');

      expect(result, const ShoppingWriteResult.written());
      final fields = (await readCreatedFields(harness)).single;
      expect(fields['name'], 'Milch');
      expect(fields['category'], 'miscellaneous');
      expect(talker.history, hasLength(1));
      final message = talker.history.single.generateTextMessage();
      expect(message, contains('FormatException'));
      expect(message, isNot(contains('Milch')));
      expect(
        harness.crashReporter.calls.where((call) => call.startsWith('problem')),
        isEmpty,
      );
    });

    test(
      'when the parser throws an error, without the text in the log',
      () async {
        final harness = await startEntryHarness(
          ThrowingShoppingItemParser(StateError('cannot read Milch')),
        );
        final talker = harness.container.read(talkerProvider)..cleanHistory();

        final result = await entryOf(harness)
            .submit(listId: 'list-a', text: 'Milch');

        expect(result, const ShoppingWriteResult.written());
        final fields = (await readCreatedFields(harness)).single;
        expect(fields['name'], 'Milch');
        expect(fields['category'], 'miscellaneous');
        expect(talker.history, hasLength(1));
        final message = talker.history.single.generateTextMessage();
        expect(message, contains('StateError'));
        expect(message, isNot(contains('Milch')));
        expect(
          harness.crashReporter.calls.where(
            (call) => call.startsWith('problem'),
          ),
          isEmpty,
        );
      },
    );

    test('when the parser returns no item', () async {
      final harness = await startEntryHarness(
        const FixedShoppingItemParser([]),
      );

      await entryOf(harness).submit(listId: 'list-a', text: 'Milch');

      final fields = (await readCreatedFields(harness)).single;
      expect(fields['name'], 'Milch');
      expect(fields['category'], 'miscellaneous');
    });
  });

  group('submit before and during the write', () {
    test('returns notReady before the first sync and removes the pending '
        'entry', () async {
      final harness = await startEntryHarness(
        RecordingShoppingItemParser(),
        scopes: null,
      );

      final result = await entryOf(harness)
          .submit(listId: 'list-a', text: 'Milch');

      expect(result, const ShoppingWriteResult.notReady());
      expect(pendingOf(harness), isEmpty);
    });

    test('returns itemsPerList for a batch past 1000 items and queues '
        'nothing', () async {
      final harness = await startEntryHarness(
        RecordingShoppingItemParser(),
        scopes: null,
      );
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

      final result = await entryOf(harness)
          .submit(listId: 'list-a', text: 'Bananen, Brot und Tomaten');

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(ShoppingListLimit.itemsPerList),
      );
      expect(await harness.readCommands(), isEmpty);
    });

    test('shows each submission as its own pending entry until its step '
        'ends', () async {
      final parser = HeldShoppingItemParser();
      final harness = await startEntryHarness(parser);
      final entry = entryOf(harness);

      final first = entry.submit(listId: 'list-a', text: '  Milch ');
      final second = entry.submit(listId: 'list-a', text: 'Milch');

      final pending = pendingOf(harness);
      expect(pending, hasLength(2));
      expect([for (final item in pending) item.listId], ['list-a', 'list-a']);
      expect([for (final item in pending) item.text], ['Milch', 'Milch']);
      expect(pending.first.id, isNot(pending.last.id));

      await pumpEventQueue();
      parser.complete(0, const [
        NewShoppingItem(name: 'Milch', category: MarketCategory.dairy),
      ]);
      await first;
      expect(pendingOf(harness).map((item) => item.id), [pending.last.id]);

      await pumpEventQueue();
      parser.complete(1, const [
        NewShoppingItem(name: 'Milch', category: MarketCategory.dairy),
      ]);
      await second;
      expect(pendingOf(harness), isEmpty);
    });
  });
}
