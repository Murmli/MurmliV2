import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _validCreate = {
  'name': 'Milk',
  'category': 'dairy',
  'language': 'de',
  'quantity': null,
  'unit': null,
};

const _serverFields = {
  'name': 'Milk',
  'quantity': 2,
  'unit': 'liter',
  'category': 'dairy',
  'checked': true,
  'language': 'de',
  'createdAt': 1000,
  'changedAt': 2000,
  'changedBy': 'member',
};

Map<String, Object?> _without(Map<String, Object?> fields, String field) =>
    {...fields}..remove(field);

void main() {
  const dataType = ShoppingListItemDataType();
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  Future<List<ShoppingListItemRow>> readItems() => (database.select(
    database.shoppingListItems,
  )..orderBy([(item) => OrderingTerm.asc(item.id)])).get();

  Future<void> writeServerItem(
    Map<String, Object?> fields, {
    String scopeId = 'list',
    String recordId = 'item',
  }) => dataType.writeServerRecord(
    database,
    scopeId: scopeId,
    recordId: recordId,
    fields: fields,
  );

  Future<void> linkRecipe(String itemId) => database
      .into(database.shoppingListItemRecipes)
      .insert(
        ShoppingListItemRecipesCompanion.insert(
          itemId: itemId,
          recipeId: 'recipe',
          recipeName: 'Pancakes',
        ),
      );

  Future<void> addMembers() => database.batch(
    (batch) => batch.insertAll(database.syncMembers, [
      for (final (scopeId, memberId, isOwn) in [
        ('list', 'member', false),
        ('list', 'own-member', true),
        ('other', 'own-member-elsewhere', true),
      ])
        SyncMembersCompanion.insert(
          scopeId: scopeId,
          memberId: memberId,
          name: memberId,
          role: 'member',
          state: 'active',
          isOwn: isOwn,
        ),
    ]),
  );

  Future<List<String>> readRecipeLinkedItemIds() async => [
    for (final link
        in await database.select(database.shoppingListItemRecipes).get())
      link.itemId,
  ];

  Matcher throwsLimitFor(String field) => throwsA(
    isA<SyncLimitExceededException>().having(
      (exception) => exception.field,
      'field',
      field,
    ),
  );

  group('checkLimits', () {
    test('a create with every field at its limits passes', () {
      dataType.checkLimits(SyncCommandKind.create, {
        ..._validCreate,
        'name': 'a' * 256,
        'quantity': 999999.999,
        'unit': 'gram',
        'checked': true,
        'language': 'deu',
        'freeText': true,
      });
    });

    for (final (description, fields, field) in [
      ('without a name', _without(_validCreate, 'name'), 'name'),
      ('with an empty name', {..._validCreate, 'name': ''}, 'name'),
      (
        'with a name of 257 characters',
        {..._validCreate, 'name': 'a' * 257},
        'name',
      ),
      ('without a category', _without(_validCreate, 'category'), 'category'),
      (
        'with an unknown category',
        {..._validCreate, 'category': 'toys'},
        'category',
      ),
      ('without a language', _without(_validCreate, 'language'), 'language'),
      (
        'with an uppercase language',
        {..._validCreate, 'language': 'DE'},
        'language',
      ),
      (
        'with a language followed by a line break',
        {..._validCreate, 'language': 'de\n'},
        'language',
      ),
      (
        'with a checked value that is no boolean',
        {..._validCreate, 'checked': 'yes'},
        'checked',
      ),
      (
        'with a freeText value that is no boolean',
        {..._validCreate, 'freeText': 'yes'},
        'freeText',
      ),
      (
        'with a quantity key but no unit key',
        {..._without(_validCreate, 'unit'), 'quantity': 1},
        'unit',
      ),
      (
        'with a unit key but no quantity key',
        {..._without(_validCreate, 'quantity'), 'unit': 'gram'},
        'quantity',
      ),
      ('with an unknown unit', {..._validCreate, 'unit': 'bucket'}, 'unit'),
      ('with a unit that is no text', {..._validCreate, 'unit': 42}, 'unit'),
      ('with a quantity of zero', {..._validCreate, 'quantity': 0}, 'quantity'),
    ]) {
      test('a create $description throws for $field', () {
        expect(
          () => dataType.checkLimits(SyncCommandKind.create, fields),
          throwsLimitFor(field),
        );
      });
    }

    for (final (description, fields, field) in [
      ('a quantity key but no unit key', {'quantity': 2}, 'unit'),
      ('a unit key but no quantity key', {'unit': 'liter'}, 'quantity'),
      ('a quantity of zero', {'quantity': 0, 'unit': null}, 'quantity'),
      (
        'a quantity above the maximum',
        {'quantity': 1000000, 'unit': null},
        'quantity',
      ),
      (
        'a quantity with four decimals',
        {'quantity': 1.2345, 'unit': null},
        'quantity',
      ),
      ('a tiny quantity', {'quantity': 1e-7, 'unit': null}, 'quantity'),
      (
        'a quantity that is no number',
        {'quantity': '2', 'unit': null},
        'quantity',
      ),
      ('a unit that is no text', {'quantity': null, 'unit': 42}, 'unit'),
      ('a language', {'language': 'de'}, 'language'),
      ('a null name', {'name': null}, 'name'),
      ('an unknown category', {'category': 'toys'}, 'category'),
      ('a checked value that is no boolean', {'checked': 1}, 'checked'),
      ('freeText', {'freeText': true}, 'freeText'),
    ]) {
      test('a setFields with $description throws for $field', () {
        expect(
          () => dataType.checkLimits(SyncCommandKind.setFields, fields),
          throwsLimitFor(field),
        );
      });
    }

    for (final (description, kind, fields) in [
      (
        'a setFields clearing quantity and unit',
        SyncCommandKind.setFields,
        {'quantity': null, 'unit': null},
      ),
      (
        'a setFields with a quantity of three decimals',
        SyncCommandKind.setFields,
        {'quantity': 0.125, 'unit': 'kilogram'},
      ),
      (
        'a setFields with a unit and no quantity',
        SyncCommandKind.setFields,
        {'quantity': null, 'unit': 'liter'},
      ),
      (
        'a setFields with a quantity and no unit',
        SyncCommandKind.setFields,
        {'quantity': 2, 'unit': null},
      ),
      (
        'a setFields sending a stored unit key this version does not know',
        SyncCommandKind.setFields,
        {'quantity': 3, 'unit': 'bucket'},
      ),
      (
        'a create with a unit and no quantity',
        SyncCommandKind.create,
        {..._validCreate, 'quantity': null, 'unit': 'liter'},
      ),
      (
        'a create with a quantity and no unit',
        SyncCommandKind.create,
        {..._validCreate, 'quantity': 2, 'unit': null},
      ),
      (
        'a setFields renaming and checking',
        SyncCommandKind.setFields,
        {'name': 'Oat milk', 'checked': true, 'category': 'dairy'},
      ),
    ]) {
      test('$description passes', () {
        dataType.checkLimits(kind, fields);
      });
    }
  });

  group('writeServerRecord', () {
    test('a complete record is stored with its server fields', () async {
      await writeServerItem(_serverFields);

      expect(await readItems(), [
        const ShoppingListItemRow(
          id: 'item',
          scopeId: 'list',
          name: 'Milk',
          quantity: 2,
          unit: 'liter',
          category: 'dairy',
          checked: true,
          aiPending: false,
          language: 'de',
          createdAt: 1000,
          changedAt: 2000,
          changedBy: 'member',
        ),
      ]);
    });

    for (final (description, fields, quantity, unit) in [
      (
        'a unit without a quantity',
        {..._serverFields, 'quantity': null},
        null,
        'liter',
      ),
      (
        'a quantity without a unit',
        {..._serverFields, 'unit': null},
        2.0,
        null,
      ),
    ]) {
      test('a record with $description keeps both values as given', () async {
        await writeServerItem(fields);

        final item = (await readItems()).single;
        expect((item.quantity, item.unit), (quantity, unit));
      });
    }

    test(
      'a replacement keeps unknown keys and ignores unknown fields',
      () async {
        await writeServerItem(_serverFields);

        await writeServerItem({
          ..._serverFields,
          'unit': 'bucket',
          'category': 'toys',
          'note': 'unknown',
        });

        final item = (await readItems()).single;
        expect((item.unit, item.category), ('bucket', 'toys'));
      },
    );

    test('a later record without aiPending clears it', () async {
      await writeServerItem({..._serverFields, 'aiPending': true});
      expect((await readItems()).single.aiPending, isTrue);

      await writeServerItem(_serverFields);

      expect((await readItems()).single.aiPending, isFalse);
    });

    test('a replacement keeps the recipe link of the item', () async {
      await writeServerItem(_serverFields);
      await linkRecipe('item');

      await writeServerItem({..._serverFields, 'name': 'Oat milk'});

      expect((await readItems()).single.name, 'Oat milk');
      expect(await readRecipeLinkedItemIds(), ['item']);
    });

    for (final (description, fields) in [
      ('a missing name', _without(_serverFields, 'name')),
      ('a missing category', _without(_serverFields, 'category')),
      ('a missing language', _without(_serverFields, 'language')),
      ('a missing createdAt', _without(_serverFields, 'createdAt')),
      ('a missing changedAt', _without(_serverFields, 'changedAt')),
      ('a name that is no text', {..._serverFields, 'name': 1}),
      ('a quantity that is no number', {..._serverFields, 'quantity': '2'}),
      (
        'a createdAt that is no integer',
        {..._serverFields, 'createdAt': '1000'},
      ),
      (
        'a changedAt that is no integer',
        {..._serverFields, 'changedAt': 2000.5},
      ),
    ]) {
      test('a record with $description throws a FormatException', () {
        expect(writeServerItem(fields), throwsFormatException);
      });
    }
  });

  group('updateRecordIfPresent and deleteRecord', () {
    test('an item id in another scope stays unchanged', () async {
      await writeServerItem(_serverFields);

      await dataType.updateRecordIfPresent(
        database,
        scopeId: 'other',
        recordId: 'item',
        fields: {'checked': false},
        time: 3000,
      );
      await dataType.deleteRecord(database, scopeId: 'other', recordId: 'item');

      final item = (await readItems()).single;
      expect((item.checked, item.changedAt), (true, 2000));
    });

    test('deleteRecord removes the item and its recipe link', () async {
      await writeServerItem(_serverFields);
      await linkRecipe('item');

      await dataType.deleteRecord(database, scopeId: 'list', recordId: 'item');

      expect(await readItems(), isEmpty);
      expect(await readRecipeLinkedItemIds(), isEmpty);
    });
  });

  group('createRecordIfMissing', () {
    test('a new item is stored with the command time as created and changed '
        'time', () async {
      await dataType.createRecordIfMissing(
        database,
        scopeId: 'list',
        recordId: 'item',
        fields: {
          ..._validCreate,
          'quantity': 2,
          'unit': 'liter',
          'checked': false,
        },
        time: 3000,
      );

      expect(await readItems(), [
        const ShoppingListItemRow(
          id: 'item',
          scopeId: 'list',
          name: 'Milk',
          quantity: 2,
          unit: 'liter',
          category: 'dairy',
          checked: false,
          aiPending: false,
          language: 'de',
          createdAt: 3000,
          changedAt: 3000,
        ),
      ]);
    });

    test('a new item names the own member of its scope', () async {
      await addMembers();

      await dataType.createRecordIfMissing(
        database,
        scopeId: 'list',
        recordId: 'item',
        fields: _validCreate,
        time: 3000,
      );

      expect((await readItems()).single.changedBy, 'own-member');
    });

    test('an existing item stays unchanged', () async {
      await writeServerItem(_serverFields);

      await dataType.createRecordIfMissing(
        database,
        scopeId: 'list',
        recordId: 'item',
        fields: {..._validCreate, 'name': 'Bread'},
        time: 3000,
      );

      final item = (await readItems()).single;
      expect(
        (item.name, item.createdAt, item.changedBy),
        ('Milk', 1000, 'member'),
      );
    });

    for (final (description, storedChangedBy, changedBy) in [
      (
        'a missing entry of its scope takes only the own one',
        'own-member-elsewhere',
        'own-member',
      ),
      ('another member stays unchanged', 'member', 'member'),
    ]) {
      test('an existing item naming $description', () async {
        await addMembers();
        await writeServerItem({..._serverFields, 'changedBy': storedChangedBy});
        final stored = (await readItems()).single;

        await dataType.createRecordIfMissing(
          database,
          scopeId: 'list',
          recordId: 'item',
          fields: {..._validCreate, 'name': 'Bread'},
          time: 3000,
        );

        expect(await readItems(), [
          stored.copyWith(changedBy: Value(changedBy)),
        ]);
      });
    }

    test('fields of the wrong type fall back and never throw', () async {
      await dataType.createRecordIfMissing(
        database,
        scopeId: 'list',
        recordId: 'item',
        fields: {'name': 42, 'quantity': 'x', 'checked': 'yes'},
        time: 3000,
      );

      expect(await readItems(), [
        const ShoppingListItemRow(
          id: 'item',
          scopeId: 'list',
          name: '',
          category: 'miscellaneous',
          checked: false,
          aiPending: false,
          language: '',
          createdAt: 3000,
          changedAt: 3000,
        ),
      ]);
    });
  });

  group('updateRecordIfPresent', () {
    test('changes only the named fields and takes the command time as '
        'changed time', () async {
      await writeServerItem(_serverFields);

      await dataType.updateRecordIfPresent(
        database,
        scopeId: 'list',
        recordId: 'item',
        fields: {'quantity': null, 'unit': null},
        time: 3000,
      );

      final item = (await readItems()).single;
      expect(
        (
          item.name,
          item.quantity,
          item.unit,
          item.checked,
          item.createdAt,
          item.changedAt,
        ),
        ('Milk', null, null, true, 1000, 3000),
      );
    });

    for (final (description, prepare, changedBy) in [
      ('the own member of its scope', addMembers, 'own-member'),
      ('nobody without a known own member', () async {}, null),
    ]) {
      test('a change replaces the person of the last change with '
          '$description', () async {
        await prepare();
        await writeServerItem(_serverFields);

        await dataType.updateRecordIfPresent(
          database,
          scopeId: 'list',
          recordId: 'item',
          fields: {'checked': false},
          time: 3000,
        );

        expect((await readItems()).single.changedBy, changedBy);
      });
    }

    test('a call without known fields changes nothing', () async {
      await addMembers();
      await writeServerItem(_serverFields);

      await dataType.updateRecordIfPresent(
        database,
        scopeId: 'list',
        recordId: 'item',
        fields: {'language': 'fr', 'note': 'unknown'},
        time: 3000,
      );

      expect((await readItems()).single.changedAt, 2000);
      expect((await readItems()).single.changedBy, 'member');
      expect((await readItems()).single.language, 'de');
    });

    test('fields of the wrong type change nothing and never throw', () async {
      await writeServerItem(_serverFields);

      await dataType.updateRecordIfPresent(
        database,
        scopeId: 'list',
        recordId: 'item',
        fields: {'name': 42, 'quantity': 'x', 'checked': 'yes', 'unit': 1},
        time: 3000,
      );

      final item = (await readItems()).single;
      expect(
        (item.name, item.quantity, item.unit, item.checked, item.changedAt),
        ('Milk', 2.0, 'liter', true, 2000),
      );
    });
  });

  group('deleteScopeRecords', () {
    test('keeps the kept items with their recipe links and the items of other '
        'scopes, and removes the recipe link of a deleted item', () async {
      for (final (scopeId, recordId) in [
        ('list', 'kept'),
        ('list', 'removed'),
        ('other', 'other-item'),
      ]) {
        await writeServerItem(
          _serverFields,
          scopeId: scopeId,
          recordId: recordId,
        );
        await linkRecipe(recordId);
      }

      await dataType.deleteScopeRecords(
        database,
        'list',
        keptRecordIds: {'kept'},
      );

      expect(
        [for (final item in await readItems()) item.id],
        ['kept', 'other-item'],
      );
      expect(
        await readRecipeLinkedItemIds(),
        unorderedEquals(['kept', 'other-item']),
      );
    });
  });
}
