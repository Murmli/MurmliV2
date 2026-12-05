import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/data/shopping_item_repository.dart';
import 'package:app/app/features/shopping_list/data/shopping_list_exceptions.dart';
import 'package:app/app/features/shopping_list/models/market_category.dart';
import 'package:app/app/features/shopping_list/models/measurement_unit.dart';
import 'package:app/app/features/shopping_list/models/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/recipe_link.dart';
import 'package:app/app/features/shopping_list/providers/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/sync/sync_test_setup.dart';
import 'drift_shopping_list_repository_test.dart' show listBlock, throwsLimit;

const listId = 'list-a';

Map<String, Object?> serverItem(
  String itemId, {
  String name = 'Milk',
  double? quantity,
  String? unit,
  String category = 'dairy',
  bool checked = false,
  int createdAt = 1,
}) => {
  'dataType': 'shoppingListItem',
  'id': itemId,
  'fields': {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'category': category,
    'checked': checked,
    'language': 'en',
    'createdAt': createdAt,
    'changedAt': createdAt,
  },
};

NewShoppingItem draft(
  String name, {
  double? quantity,
  MeasurementUnit? unit,
  RecipeLink? recipeLink,
}) => NewShoppingItem(
  name: name,
  category: MarketCategory.dairy,
  quantity: quantity,
  unit: unit,
  recipeLink: recipeLink,
);

void main() {
  late SyncTestHarness harness;
  late ShoppingItemRepository repository;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [ShoppingListDataType(), ShoppingListItemDataType()],
    );
    repository = harness.container.read(shoppingItemRepositoryProvider);
  });

  Future<List<ShoppingListItemRow>> readItemRows() =>
      harness.database.select(harness.database.shoppingListItems).get();

  Future<List<ShoppingListItemRecipeRow>> readRecipeRows() =>
      harness.database.select(harness.database.shoppingListItemRecipes).get();

  Future<List<Map<String, Object?>>> readCommandFields() async => [
    for (final command in await harness.readCommands())
      jsonDecode(command.fields!) as Map<String, Object?>,
  ];

  Future<void> expectNothingWritten() async {
    expect(await harness.readCommands(), isEmpty);
    expect(await readRecipeRows(), isEmpty);
  }

  Future<void> startWithList({List<Object?> items = const []}) => harness
      .completeFirstRound(scopes: [listBlock(listId, 'Alpha', items: items)]);

  group('watchItems', () {
    test('emits only the items of the requested list', () async {
      await harness.completeFirstRound(
        scopes: [
          listBlock('list-a', 'Alpha', items: [serverItem('item-a')]),
          listBlock('list-b', 'Beta', items: [serverItem('item-b')]),
        ],
      );

      final items = await repository.watchItems('list-b').first;

      expect([for (final item in items) item.id], ['item-b']);
    });

    test('reads an unknown category as miscellaneous and an unknown unit as '
        'no unit while both stored keys stay', () async {
      await startWithList(
        items: [
          serverItem('item-1', category: 'toys', quantity: 2, unit: 'bucket'),
          serverItem('item-2', quantity: 1.5, unit: 'liter'),
        ],
      );

      final items = {
        for (final item in await repository.watchItems(listId).first)
          item.id: item,
      };

      expect(items['item-1']!.category, MarketCategory.miscellaneous);
      expect(items['item-1']!.unit, isNull);
      expect(items['item-1']!.unitKey, 'bucket');
      expect(items['item-2']!.unit, MeasurementUnit.liter);
      expect(items['item-2']!.unitKey, 'liter');
      final row = (await readItemRows()).singleWhere(
        (row) => row.id == 'item-1',
      );
      expect(row.category, 'toys');
      expect(row.unit, 'bucket');
    });

    test('reads the times of the server as UTC and a missing recipe link as '
        'null', () async {
      await startWithList(items: [serverItem('item-1', createdAt: 5000)]);

      final item = (await repository.watchItems(listId).first).single;

      expect(
        item.createdAt,
        DateTime.fromMillisecondsSinceEpoch(5000, isUtc: true),
      );
      expect(item.recipeLink, isNull);
      expect(item.changedBy, isNull);
    });
  });

  group('addItems', () {
    setUp(() async {
      await startWithList();
    });

    test('queues a create with the given language and shows the item with '
        'the command time', () async {
      final itemIds = await repository.addItems(listId, [
        draft('Milk', quantity: 2, unit: MeasurementUnit.liter),
      ], language: 'de');

      final command = (await harness.readCommands()).single;
      expect(command.kind, 'create');
      expect(command.dataType, 'shoppingListItem');
      expect(command.scopeId, listId);
      expect(command.recordId, itemIds.single);
      expect(jsonDecode(command.fields!), {
        'name': 'Milk',
        'quantity': 2,
        'unit': 'liter',
        'category': 'dairy',
        'checked': false,
        'language': 'de',
      });
      final item = (await repository.watchItems(listId).first).single;
      expect(item.id, itemIds.single);
      expect(item.listId, listId);
      expect(item.name, 'Milk');
      expect(item.quantity, 2);
      expect(item.unit, MeasurementUnit.liter);
      expect(item.category, MarketCategory.dairy);
      expect(item.checked, isFalse);
      expect(item.language, 'de');
      expect(item.createdAt, harness.now);
      expect(item.changedAt, harness.now);
      expect(item.changedBy, isNull);
    });

    test('shows the items in creation order and in id order for the same '
        'millisecond', () async {
      final firstId = (await repository.addItems(listId, [
        draft('First'),
      ], language: 'en')).single;
      harness.now = harness.now.add(const Duration(seconds: 1));
      final sameTimeIds = await repository.addItems(listId, [
        draft('Second'),
        draft('Third'),
        draft('Fourth'),
      ], language: 'en');

      final items = await repository.watchItems(listId).first;

      expect(
        [for (final item in items) item.id],
        [
          firstId,
          ...[...sameTimeIds]..sort(),
        ],
      );
    });

    test('creates one item for every draft, also with the same name', () async {
      final itemIds = await repository.addItems(listId, [
        draft('Milk'),
        draft('Milk'),
      ], language: 'en');

      expect(itemIds.toSet(), hasLength(2));
      expect(await harness.readCommands(), hasLength(2));
      expect(await readItemRows(), hasLength(2));
    });

    test('writes nothing for an empty list of drafts', () async {
      expect(
        await repository.addItems(listId, const [], language: 'en'),
        isEmpty,
      );

      await expectNothingWritten();
    });

    test('stores the trimmed name', () async {
      await repository.addItems(listId, [draft('  Milch ')], language: 'de');

      expect((await readItemRows()).single.name, 'Milch');
      expect((await readCommandFields()).single['name'], 'Milch');
    });

    test('accepts a name of 256 UTF-16 units', () async {
      await repository.addItems(listId, [draft('😀' * 128)], language: 'en');

      expect(await readItemRows(), hasLength(1));
    });

    test('rejects an empty name and writes nothing', () async {
      await expectLater(
        repository.addItems(listId, [draft('   ')], language: 'en'),
        throwsLimit(ShoppingListLimit.itemNameEmpty),
      );

      await expectNothingWritten();
      expect(await readItemRows(), isEmpty);
    });

    test('rejects a name over 256 UTF-16 units and writes nothing', () async {
      await expectLater(
        repository.addItems(listId, [draft('😀' * 129)], language: 'en'),
        throwsLimit(ShoppingListLimit.itemNameTooLong),
      );

      await expectNothingWritten();
      expect(await readItemRows(), isEmpty);
    });

    test('writes none of the drafts when one of them is invalid', () async {
      await expectLater(
        repository.addItems(listId, [
          draft('Milk'),
          draft(' '),
        ], language: 'en'),
        throwsLimit(ShoppingListLimit.itemNameEmpty),
      );

      await expectNothingWritten();
      expect(await readItemRows(), isEmpty);
    });

    test('rounds the quantity to three decimals before storing and '
        'sending it', () async {
      await repository.addItems(listId, [
        draft('Milk', quantity: 1.23456),
      ], language: 'en');

      expect((await readItemRows()).single.quantity, 1.235);
      expect((await readCommandFields()).single['quantity'], 1.235);
    });

    for (final quantity in [0.0004, 0.0, -1.0, 1000000.0, double.nan]) {
      test('rejects the quantity $quantity and writes nothing', () async {
        await expectLater(
          repository.addItems(listId, [
            draft('Milk', quantity: quantity),
          ], language: 'en'),
          throwsLimit(ShoppingListLimit.quantityOutOfRange),
        );

        await expectNothingWritten();
        expect(await readItemRows(), isEmpty);
      });
    }

    test('accepts a unit without a quantity and sends both keys', () async {
      await repository.addItems(listId, [
        draft('Milk', unit: MeasurementUnit.liter),
      ], language: 'en');

      final row = (await readItemRows()).single;
      expect(row.quantity, isNull);
      expect(row.unit, 'liter');
      expect(
        (await readCommandFields()).single,
        containsPair('quantity', null),
      );
      expect((await readCommandFields()).single, containsPair('unit', 'liter'));
    });

    test('accepts a quantity without a unit and sends both keys', () async {
      await repository.addItems(listId, [
        draft('Milk', quantity: 2),
      ], language: 'en');

      final fields = (await readCommandFields()).single;
      expect(fields, containsPair('quantity', 2));
      expect(fields, containsPair('unit', null));
      expect((await readItemRows()).single.unit, isNull);
    });

    test('rejects a language code the server would reject and writes '
        'nothing', () async {
      await expectLater(
        repository.addItems(listId, [draft('Milk')], language: 'EN'),
        throwsLimit(ShoppingListLimit.invalidValue),
      );

      await expectNothingWritten();
      expect(await readItemRows(), isEmpty);
    });

    test('stores no link row for a draft without a recipe link', () async {
      await repository.addItems(listId, [draft('Milk')], language: 'en');

      expect(await readRecipeRows(), isEmpty);
      expect(
        (await repository.watchItems(listId).first).single.recipeLink,
        isNull,
      );
    });

    test('stores the recipe link unchanged in the same write as the item and '
        'reads it back', () async {
      final itemId = (await repository.addItems(listId, [
        draft(
          'Käse',
          recipeLink: const RecipeLink(
            recipeId: 'recipe-1',
            recipeName: 'Käsespätzle ',
          ),
        ),
      ], language: 'de')).single;

      final rows = await readRecipeRows();
      expect(rows, hasLength(1));
      expect(rows.single.itemId, itemId);
      expect(
        (await repository.watchItems(listId).first).single.recipeLink,
        const RecipeLink(recipeId: 'recipe-1', recipeName: 'Käsespätzle '),
      );
      expect(
        jsonDecode((await harness.readCommands()).single.fields!),
        isNot(contains('recipeId')),
      );
    });

    test('stores an empty recipe id and name as given', () async {
      await repository.addItems(listId, [
        draft(
          'Käse',
          recipeLink: const RecipeLink(recipeId: '', recipeName: ''),
        ),
      ], language: 'de');

      expect(
        (await repository.watchItems(listId).first).single.recipeLink,
        const RecipeLink(recipeId: '', recipeName: ''),
      );
    });

    test('throws ShoppingListUnavailableException for a list that does not '
        'exist locally and writes nothing', () async {
      await expectLater(
        repository.addItems('missing', [draft('Milk')], language: 'en'),
        throwsA(isA<ShoppingListUnavailableException>()),
      );

      await expectNothingWritten();
      expect(await readItemRows(), isEmpty);
    });
  });

  group('addItems limit of items per list', () {
    Future<void> startWithItems(int count) => startWithList(
      items: [
        for (var index = 0; index < count; index++)
          serverItem('item-$index', checked: index.isEven),
      ],
    );

    test('throws the limit for one more item at 1000 items, checked ones '
        'included', () async {
      await startWithItems(1000);

      await expectLater(
        repository.addItems(listId, [draft('Milk')], language: 'en'),
        throwsLimit(ShoppingListLimit.itemsPerList),
      );

      await expectNothingWritten();
      expect(await readItemRows(), hasLength(1000));
    });

    test('accepts the item that makes 1000', () async {
      await startWithItems(999);

      await repository.addItems(listId, [draft('Milk')], language: 'en');

      expect(await readItemRows(), hasLength(1000));
    });

    test('writes neither item of a batch of two at 999 items', () async {
      await startWithItems(999);

      await expectLater(
        repository.addItems(listId, [
          draft(
            'Milk',
            recipeLink: const RecipeLink(recipeId: 'r', recipeName: 'n'),
          ),
          draft(
            'Cheese',
            recipeLink: const RecipeLink(recipeId: 'r', recipeName: 'n'),
          ),
        ], language: 'en'),
        throwsLimit(ShoppingListLimit.itemsPerList),
      );

      await expectNothingWritten();
      expect(await readItemRows(), hasLength(999));
    });

    test('counts only the items of the given list', () async {
      await harness.completeFirstRound(
        scopes: [
          listBlock('list-a', 'Alpha', items: [serverItem('item-a')]),
          listBlock('list-b', 'Beta'),
        ],
      );

      await repository.addItems('list-b', [draft('Milk')], language: 'en');

      expect(await readItemRows(), hasLength(2));
    });
  });

  test('a write before the first completed sync throws '
      'SyncNotReadyException and changes nothing', () async {
    await expectLater(
      repository.addItems(listId, [draft('Milk')], language: 'en'),
      throwsA(isA<SyncNotReadyException>()),
    );

    await expectNothingWritten();
  });
}
