import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/data/items/shopping_item_repository.dart';
import 'package:app/app/features/shopping_list/data/shopping_list_exceptions.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/recipe_link.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../lists/drift_shopping_list_repository_test.dart'
    show listBlock, otherMember, ownMember, throwsLimit;

const listId = 'list-a';

Map<String, Object?> serverItem(
  String itemId, {
  String name = 'Milk',
  double? quantity,
  String? unit,
  String category = 'dairy',
  bool checked = false,
  bool? aiPending,
  int createdAt = 1,
  int? changedAt,
  String? changedBy,
}) => {
  'dataType': 'shoppingListItem',
  'id': itemId,
  'fields': {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'category': category,
    'checked': checked,
    'aiPending': ?aiPending,
    'language': 'en',
    'createdAt': createdAt,
    'changedAt': changedAt ?? createdAt,
    'changedBy': changedBy,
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
      dataTypes: const [
        ShoppingListDataType(),
        ShoppingListItemDataType(),
        ShoppingCategoryOrderDataType(),
      ],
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
      expect(item.changedBy, 'own-member');
    });

    test('a waiting item names the new own entry after joining the list '
        'again', () async {
      await repository.addItems(listId, [draft('Milk')], language: 'en');
      harness.server.answer(
        (requestBody) => harness.response(
          token: 'second',
          results: [
            for (final commandId in sentCommandIds(requestBody))
              commandResult(commandId, 'failed'),
          ],
          scopes: [
            scopeBlock(
              listId,
              kind: 'shoppingList',
              members: [serverMember('new-own-member', isOwn: true)],
            ),
          ],
        ),
      );

      expect(await harness.core.runRound(), roundOutcome);

      final item = (await repository.watchItems(listId).first).single;
      expect(item.changedBy, 'new-own-member');
      expect(await harness.readCommands(), hasLength(1));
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

  group('last change', () {
    const hold = Duration(minutes: 1);

    Future<ShoppingItem> readItem() async =>
        (await repository.watchItems(listId).first).single;

    Future<(String?, int)> readLastChange() async {
      final item = await readItem();
      return (item.changedBy, item.changedAt.millisecondsSinceEpoch);
    }

    Future<void> receive({required String token, required Object? item}) async {
      harness.server.answer(
        (_) => harness.response(
          token: token,
          scopes: [
            scopeBlock(
              listId,
              kind: 'shoppingList',
              records: [item],
              members: [ownMember('owner'), otherMember('anna', 'Anna')],
            ),
          ],
        ),
      );
      await harness.core.runRound();
    }

    setUp(
      () => harness.completeFirstRound(
        scopes: [
          listBlock(
            listId,
            'Alpha',
            items: [serverItem('item', changedAt: 5000, changedBy: 'anna')],
            otherMembers: [otherMember('anna', 'Anna')],
          ),
        ],
      ),
    );

    test('an own change without a round names the own member', () async {
      expect(await readLastChange(), ('anna', 5000));

      await repository.setChecked('item', checked: true);

      expect((await readItem()).changedBy, 'own-member');
      expect(harness.server.requests, hasLength(1));
    });

    test('an own change still waiting stays the last one after a response '
        'with a change of another person', () async {
      await repository.setChecked('item', checked: true, hold: hold);

      await receive(
        token: 'second',
        item: serverItem(
          'item',
          name: 'Oat milk',
          changedAt: 6000,
          changedBy: 'anna',
        ),
      );

      final item = await readItem();
      expect(
        (item.name, item.checked, item.changedBy),
        ('Oat milk', true, 'own-member'),
      );
    });

    test('taking back a held check restores person and time', () async {
      final held = await repository.setChecked(
        'item',
        checked: true,
        hold: hold,
      );
      expect((await readItem()).changedBy, 'own-member');

      expect(await repository.withdraw(held), isTrue);

      expect(await readLastChange(), ('anna', 5000));
    });

    test('taking back a held deletion restores person and time', () async {
      final held = await repository.deleteItems(['item'], hold: hold);
      expect(await repository.watchItems(listId).first, isEmpty);

      expect(await repository.withdraw(held), isTrue);

      expect(await readLastChange(), ('anna', 5000));
    });

    test('taking back a held deletion after a change of another person '
        'shows that person and time', () async {
      final held = await repository.deleteItems(['item'], hold: hold);
      await receive(
        token: 'second',
        item: serverItem('item', changedAt: 6000, changedBy: 'own-member'),
      );

      expect(await repository.withdraw(held), isTrue);

      expect(await readLastChange(), ('own-member', 6000));
    });
  });

  group('aiPending', () {
    const hold = Duration(minutes: 1);

    Future<ShoppingItem> readItem() async =>
        (await repository.watchItems(listId).first).single;

    Future<void> startWithPendingItem({bool checked = false}) => startWithList(
      items: [serverItem('item', checked: checked, aiPending: true)],
    );

    test('an own rename keeps it, also when a response arrives while the '
        'rename still waits', () async {
      await startWithPendingItem();

      await repository.updateItem(
        await readItem(),
        const ShoppingItemEdit(
          name: 'Oat milk',
          quantity: null,
          unitKey: null,
          category: MarketCategory.dairy,
        ),
      );
      final renamed = await readItem();
      expect((renamed.name, renamed.aiPending), ('Oat milk', true));

      harness.server.answer(
        (_) => harness.response(
          token: 'second',
          scopes: [
            listBlock(
              listId,
              'Alpha',
              items: [serverItem('item', changedAt: 6000, aiPending: true)],
            ),
          ],
        ),
      );
      await harness.core.runRound();

      expect(await harness.readCommands(), hasLength(1));
      final replayed = await readItem();
      expect((replayed.name, replayed.aiPending), ('Oat milk', true));
    });

    test('taking back a held check keeps it', () async {
      await startWithPendingItem();
      final held = await repository.setChecked(
        'item',
        checked: true,
        hold: hold,
      );

      expect(await repository.withdraw(held), isTrue);

      final item = await readItem();
      expect((item.checked, item.aiPending), (false, true));
    });

    test('taking back the held deletion of a checked item keeps it', () async {
      await startWithPendingItem(checked: true);
      final held = await repository.deleteItems(['item'], hold: hold);

      expect(await repository.withdraw(held), isTrue);

      final item = await readItem();
      expect((item.checked, item.aiPending), (true, true));
    });

    test('an item created anew in place of a deleted one does not send '
        'it', () async {
      await startWithPendingItem();
      final deleted = await readItem();
      await repository.deleteItems(['item']);

      await repository.restoreItems([deleted]);

      final create = (await harness.readCommands()).last;
      expect(create.kind, 'create');
      expect(jsonDecode(create.fields!), isNot(contains('aiPending')));
      expect((await readItem()).aiPending, isFalse);
    });
  });

  group('updateItem', () {
    Future<void> startWithMilk() => startWithList(
      items: [serverItem('item-1', quantity: 2, unit: 'liter')],
    );

    Future<ShoppingItem> readOnlyItem() async =>
        (await repository.watchItems(listId).first).single;

    Future<void> updateMilk({
      String name = 'Milk',
      double? quantity = 2,
      String? unitKey = 'liter',
      MarketCategory category = MarketCategory.dairy,
    }) async => repository.updateItem(
      await readOnlyItem(),
      ShoppingItemEdit(
        name: name,
        quantity: quantity,
        unitKey: unitKey,
        category: category,
      ),
    );

    Future<void> expectNothingQueued() async {
      expect(await harness.readCommands(), isEmpty);
    }

    test('queues nothing for the values of the read model', () async {
      await startWithMilk();
      final item = await readOnlyItem();

      await repository.updateItem(
        item,
        ShoppingItemEdit(
          name: item.name,
          quantity: item.quantity,
          unitKey: item.unitKey,
          category: item.category,
        ),
      );

      await expectNothingQueued();
    });

    test('compares the trimmed name and the rounded quantity', () async {
      await startWithMilk();

      await updateMilk(name: '  Milk ', quantity: 2.0001);

      await expectNothingQueued();
    });

    test('queues one setFields with the three changed groups and keeps the '
        'creation time and the recipe link', () async {
      await startWithList();
      final itemId = (await repository.addItems(listId, [
        draft(
          'Milk',
          quantity: 2,
          unit: MeasurementUnit.liter,
          recipeLink: const RecipeLink(recipeId: 'r-1', recipeName: 'Soup'),
        ),
      ], language: 'en')).single;
      final createdAt = harness.now;
      harness.now = harness.now.add(const Duration(minutes: 5));

      await repository.updateItem(
        await readOnlyItem(),
        const ShoppingItemEdit(
          name: ' Oat milk ',
          quantity: 1.23456,
          unitKey: 'kilogram',
          category: MarketCategory.beverages,
        ),
      );

      final commands = await harness.readCommands();
      expect(commands, hasLength(2));
      expect(commands.last.kind, 'setFields');
      expect(commands.last.recordId, itemId);
      expect(jsonDecode(commands.last.fields!), {
        'name': 'Oat milk',
        'quantity': 1.235,
        'unit': 'kilogram',
        'category': 'beverages',
      });
      final item = (await repository.watchItems(listId).first).single;
      expect(item.name, 'Oat milk');
      expect(item.createdAt, createdAt);
      expect(item.changedAt, harness.now);
      expect(
        item.recipeLink,
        const RecipeLink(recipeId: 'r-1', recipeName: 'Soup'),
      );
    });

    group('after a sync round changed the item', () {
      late ShoppingItem start;

      setUp(() async {
        await startWithMilk();
        start = (await repository.watchItems(listId).first).single;
        harness.server.answer(
          (requestBody) => harness.response(
            token: 'second-token',
            scopes: [
              scopeBlock(
                listId,
                kind: 'shoppingList',
                records: [
                  serverItem(
                    'item-1',
                    quantity: 5,
                    unit: 'kilogram',
                    category: 'beverages',
                  ),
                ],
              ),
            ],
          ),
        );
        expect(await harness.core.runRound(), roundOutcome);
      });

      Future<void> updateStart({
        String? name,
        double? quantity,
        MarketCategory? category,
      }) => repository.updateItem(
        start,
        ShoppingItemEdit(
          name: name ?? start.name,
          quantity: quantity ?? start.quantity,
          unitKey: start.unitKey,
          category: category ?? start.category,
        ),
      );

      test('a changed name sends only the name and keeps the synced '
          'groups', () async {
        await updateStart(name: 'Oat milk');

        expect(await readCommandFields(), [
          {'name': 'Oat milk'},
        ]);
        final row = (await readItemRows()).single;
        expect(row.name, 'Oat milk');
        expect(row.quantity, 5);
        expect(row.unit, 'kilogram');
        expect(row.category, 'beverages');
      });

      test('a changed quantity sends the whole amount group as edited and '
          'keeps the synced category', () async {
        await updateStart(quantity: 3);

        expect(await readCommandFields(), [
          {'quantity': 3, 'unit': 'liter'},
        ]);
        final row = (await readItemRows()).single;
        expect(row.quantity, 3);
        expect(row.unit, 'liter');
        expect(row.category, 'beverages');
      });

      test('a category already stored by the sync queues nothing', () async {
        await updateStart(category: MarketCategory.beverages);

        await expectNothingQueued();
      });
    });

    final cases =
        <
          (
            String,
            ({
              String name,
              double? quantity,
              String? unitKey,
              MarketCategory category,
            }),
            Map<String, Object?>,
          )
        >[
          (
            'only the unit changed queues quantity and unit together',
            (
              name: 'Milk',
              quantity: 2,
              unitKey: 'gram',
              category: MarketCategory.dairy,
            ),
            {'quantity': 2, 'unit': 'gram'},
          ),
          (
            'only the quantity changed queues quantity with the unchanged '
                'unit',
            (
              name: 'Milk',
              quantity: 3,
              unitKey: 'liter',
              category: MarketCategory.dairy,
            ),
            {'quantity': 3, 'unit': 'liter'},
          ),
          (
            'only the category changed queues only the category',
            (
              name: 'Milk',
              quantity: 2,
              unitKey: 'liter',
              category: MarketCategory.beverages,
            ),
            {'category': 'beverages'},
          ),
          (
            'a cleared quantity with the unit kept is accepted',
            (
              name: 'Milk',
              quantity: null,
              unitKey: 'liter',
              category: MarketCategory.dairy,
            ),
            {'quantity': null, 'unit': 'liter'},
          ),
          (
            'a cleared unit with the quantity kept is accepted',
            (
              name: 'Milk',
              quantity: 2,
              unitKey: null,
              category: MarketCategory.dairy,
            ),
            {'quantity': 2, 'unit': null},
          ),
        ];
    for (final (description, values, expectedFields) in cases) {
      test(description, () async {
        await startWithMilk();

        await updateMilk(
          name: values.name,
          quantity: values.quantity,
          unitKey: values.unitKey,
          category: values.category,
        );

        expect(await readCommandFields(), [expectedFields]);
      });
    }

    test('rejects a quantity over the maximum and changes nothing', () async {
      await startWithMilk();

      await expectLater(
        updateMilk(quantity: 1000000),
        throwsLimit(ShoppingListLimit.quantityOutOfRange),
      );

      await expectNothingQueued();
      expect((await readItemRows()).single.quantity, 2);
    });

    test('rejects an empty and a too long name and changes nothing', () async {
      await startWithMilk();

      await expectLater(
        updateMilk(name: '  '),
        throwsLimit(ShoppingListLimit.itemNameEmpty),
      );
      await expectLater(
        updateMilk(name: 'x' * 257),
        throwsLimit(ShoppingListLimit.itemNameTooLong),
      );

      await expectNothingQueued();
      expect((await readItemRows()).single.name, 'Milk');
    });

    group('with a unit key this version does not know', () {
      setUp(() async {
        await startWithList(
          items: [
            serverItem(
              'item-1',
              name: 'Milk',
              quantity: 2,
              unit: 'bucket',
              category: 'toys',
            ),
          ],
        );
      });

      Future<void> updateBucket({
        String name = 'Milk',
        double? quantity = 2,
        String? unitKey = 'bucket',
      }) async => repository.updateItem(
        await readOnlyItem(),
        ShoppingItemEdit(
          name: name,
          quantity: quantity,
          unitKey: unitKey,
          category: MarketCategory.miscellaneous,
        ),
      );

      test('a changed quantity sends the stored key back unchanged and the '
          'row keeps it', () async {
        await updateBucket(quantity: 3);

        expect(await readCommandFields(), [
          {'quantity': 3, 'unit': 'bucket'},
        ]);
        final row = (await readItemRows()).single;
        expect(row.quantity, 3);
        expect(row.unit, 'bucket');
      });

      test('a cleared quantity sends the stored key back unchanged', () async {
        await updateBucket(quantity: null);

        expect(await readCommandFields(), [
          {'quantity': null, 'unit': 'bucket'},
        ]);
        expect((await readItemRows()).single.unit, 'bucket');
      });

      test(
        'another unknown key throws invalidValue and changes nothing',
        () async {
          await expectLater(
            updateBucket(quantity: 3, unitKey: 'crate'),
            throwsLimit(ShoppingListLimit.invalidValue),
          );

          await expectNothingQueued();
          final row = (await readItemRows()).single;
          expect(row.quantity, 2);
          expect(row.unit, 'bucket');
        },
      );

      test('a chosen known unit replaces the stored key', () async {
        await updateBucket(unitKey: 'liter');

        expect(await readCommandFields(), [
          {'quantity': 2, 'unit': 'liter'},
        ]);
        expect((await readItemRows()).single.unit, 'liter');
      });

      test('a chosen no unit replaces the stored key', () async {
        await updateBucket(unitKey: null);

        expect(await readCommandFields(), [
          {'quantity': 2, 'unit': null},
        ]);
        expect((await readItemRows()).single.unit, isNull);
      });

      test('a changed name sends only the name and keeps both stored '
          'keys', () async {
        await updateBucket(name: 'Oat milk');

        expect(await readCommandFields(), [
          {'name': 'Oat milk'},
        ]);
        final row = (await readItemRows()).single;
        expect(row.category, 'toys');
        expect(row.unit, 'bucket');
      });
    });

    test('does nothing for an item that does not exist locally', () async {
      await startWithMilk();

      final item = await readOnlyItem();

      await repository.updateItem(
        item.copyWith(id: 'missing'),
        const ShoppingItemEdit(
          name: 'Oat milk',
          quantity: 1,
          unitKey: null,
          category: MarketCategory.dairy,
        ),
      );

      await expectNothingQueued();
    });
  });

  group('setChecked', () {
    setUp(() async {
      await startWithList(items: [serverItem('item-1')]);
    });

    test('queues checked true and shows the item checked', () async {
      await repository.setChecked('item-1', checked: true);

      expect(await readCommandFields(), [
        {'checked': true},
      ]);
      expect(
        (await repository.watchItems(listId).first).single.checked,
        isTrue,
      );
    });

    test('queues checked false for a checked item', () async {
      await repository.setChecked('item-1', checked: true);
      await repository.setChecked('item-1', checked: false);

      expect(await readCommandFields(), [
        {'checked': true},
        {'checked': false},
      ]);
      expect(
        (await repository.watchItems(listId).first).single.checked,
        isFalse,
      );
    });

    test('queues the value again when the item already has it', () async {
      await repository.setChecked('item-1', checked: false);

      expect(await readCommandFields(), [
        {'checked': false},
      ]);
    });

    test('does nothing for an item that does not exist locally', () async {
      await repository.setChecked('missing', checked: true);

      expect(await harness.readCommands(), isEmpty);
    });
  });

  group('deleteItems', () {
    test('queues a delete and removes the item with its recipe link', () async {
      await startWithList();
      final itemId = (await repository.addItems(listId, [
        draft(
          'Milk',
          recipeLink: const RecipeLink(recipeId: 'r-1', recipeName: 'Soup'),
        ),
      ], language: 'en')).single;

      await repository.deleteItems([itemId]);

      final command = (await harness.readCommands()).last;
      expect(command.kind, 'delete');
      expect(command.scopeId, listId);
      expect(command.recordId, itemId);
      expect(await readItemRows(), isEmpty);
      expect(await readRecipeRows(), isEmpty);
    });

    test('queues one delete per item and leaves the category order '
        'unchanged', () async {
      await harness.completeFirstRound(
        records: [
          {
            'dataType': 'shoppingCategoryOrder',
            'id': personalScopeId,
            'fields': {
              'categories': ['dairy', 'vegetables'],
            },
          },
        ],
        scopes: [
          listBlock(
            listId,
            'Alpha',
            items: [serverItem('item-1'), serverItem('item-2')],
          ),
        ],
      );

      await repository.deleteItems(['item-1', 'item-2']);

      final commands = await harness.readCommands();
      expect(
        [for (final command in commands) command.kind],
        ['delete', 'delete'],
      );
      expect(
        {for (final command in commands) command.recordId},
        {'item-1', 'item-2'},
      );
      expect(await readItemRows(), isEmpty);
      final orders = await harness.database
          .select(harness.database.shoppingCategoryOrders)
          .get();
      expect(orders.single.categories, ['dairy', 'vegetables']);
    });

    test('queues deletes only for the ids the device knows', () async {
      await startWithList(
        items: [
          serverItem('item-1', checked: true),
          serverItem('item-2'),
          serverItem('item-3', checked: true),
        ],
      );

      await repository.deleteItems(['item-1', 'item-3', 'unknown', 'item-1']);

      expect(
        [for (final command in await harness.readCommands()) command.recordId],
        ['item-1', 'item-3'],
      );
      expect([for (final row in await readItemRows()) row.id], ['item-2']);
    });

    test('does nothing for no ids and for ids that do not exist', () async {
      await startWithList(items: [serverItem('item-1')]);

      await repository.deleteItems(const []);
      await repository.deleteItems(['missing']);

      expect(await harness.readCommands(), isEmpty);
      expect(await readItemRows(), hasLength(1));
    });
  });

  group('deleteCheckedItems', () {
    test(
      'queues deletes only for known ids whose item is still checked',
      () async {
        await startWithList(
          items: [
            serverItem('item-1', checked: true),
            serverItem('item-2'),
            serverItem('item-3', checked: true),
          ],
        );

        await repository.deleteCheckedItems([
          'item-1',
          'item-2',
          'unknown',
          'item-3',
        ]);

        expect(
          [
            for (final command in await harness.readCommands())
              command.recordId,
          ],
          ['item-1', 'item-3'],
        );
        expect([for (final row in await readItemRows()) row.id], ['item-2']);
      },
    );
  });

  group('recipe links and full states', () {
    const link = RecipeLink(recipeId: 'r-1', recipeName: 'Soup');

    Map<String, Object?> fullStateOf(List<Object?> items) => scopeBlock(
      listId,
      kind: 'shoppingList',
      fullState: true,
      records: [
        {
          'dataType': 'shoppingList',
          'id': listId,
          'fields': {'name': 'Alpha'},
        },
        ...items,
      ],
      members: [ownMember('owner')],
    );

    Future<List<String>> addTwoLinkedItems() async {
      await startWithList();
      return repository.addItems(listId, [
        draft('Milk', recipeLink: link),
        draft('Eggs', recipeLink: link),
      ], language: 'en');
    }

    test('a full state keeps the link of an item it contains and removes '
        'the item it no longer contains with its link', () async {
      final itemIds = await addTwoLinkedItems();
      harness.server.answer(
        (requestBody) => harness.response(
          token: 'second-token',
          results: [
            for (final commandId in sentCommandIds(requestBody))
              commandResult(commandId, 'applied'),
          ],
          scopes: [
            fullStateOf([serverItem(itemIds.first, name: 'Milk')]),
          ],
        ),
      );

      expect(await harness.core.runRound(), roundOutcome);

      final items = await repository.watchItems(listId).first;
      expect([for (final item in items) item.id], [itemIds.first]);
      expect(items.single.recipeLink, link);
      expect(
        [for (final row in await readRecipeRows()) row.itemId],
        [itemIds.first],
      );
    });

    test('a server update of an item keeps its link', () async {
      final itemIds = await addTwoLinkedItems();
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
              records: [serverItem(itemIds.first, name: 'Oat milk')],
            ),
          ],
        ),
      );

      expect(await harness.core.runRound(), roundOutcome);

      final item = (await repository.watchItems(listId).first).first;
      expect(item.name, 'Oat milk');
      expect(item.recipeLink, link);
    });

    test('a full state that arrives before the server processed the create '
        'removes the link and the queued create brings the item back without '
        'it', () async {
      final itemIds = await addTwoLinkedItems();
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          scopes: [fullStateOf(const [])],
        ),
      );

      expect(await harness.core.runRound(), roundOutcome);

      final items = await repository.watchItems(listId).first;
      expect({for (final item in items) item.id}, itemIds.toSet());
      expect([for (final item in items) item.recipeLink], [null, null]);
      expect(await readRecipeRows(), isEmpty);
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

  final notReadyCases = <(String, Future<void> Function())>[
    (
      'addItems without drafts',
      () => repository.addItems(listId, const [], language: 'en'),
    ),
    (
      'addItems with an empty name',
      () => repository.addItems(listId, [draft('   ')], language: 'en'),
    ),
    (
      'updateItem with an empty name',
      () => repository.updateItem(
        ShoppingItem(
          id: 'item-1',
          listId: listId,
          name: 'Milk',
          quantity: null,
          unitKey: null,
          category: MarketCategory.dairy,
          checked: false,
          aiPending: false,
          language: 'en',
          createdAt: DateTime.utc(2026),
          changedAt: DateTime.utc(2026),
          changedBy: null,
          recipeLink: null,
        ),
        const ShoppingItemEdit(
          name: '   ',
          quantity: null,
          unitKey: null,
          category: MarketCategory.dairy,
        ),
      ),
    ),
    ('deleteItems without ids', () => repository.deleteItems(const [])),
    (
      'deleteCheckedItems without ids',
      () => repository.deleteCheckedItems(const []),
    ),
  ];
  for (final (description, write) in notReadyCases) {
    test('$description before the first completed sync throws '
        'SyncNotReadyException and changes nothing', () async {
      await expectLater(write(), throwsA(isA<SyncNotReadyException>()));

      await expectNothingWritten();
      expect(await readItemRows(), isEmpty);
    });
  }
}
