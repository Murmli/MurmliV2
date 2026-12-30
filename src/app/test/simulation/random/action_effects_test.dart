import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/shopping_list/data/items/shopping_item_mapping.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../notes/note_data_type.dart';
import 'action_effects.dart';

const _milk = ShoppingListItemRow(
  id: 'milk',
  scopeId: 'list',
  name: 'Milch',
  quantity: 2,
  unit: 'liter',
  category: 'dairy',
  checked: false,
  aiPending: false,
  language: 'de',
  createdAt: 1000,
  changedAt: 1000,
);

const _newMilk = NewShoppingItem(
  name: 'Milch',
  quantity: 2,
  unit: MeasurementUnit.liter,
  category: MarketCategory.dairy,
);

void main() {
  late AppDatabase database;
  late ActionEffects effects;

  setUp(() {
    database = openDeviceDatabase();
    effects = ActionEffects(database, deviceName: 'device a');
  });

  tearDown(() => database.close());

  Future<void> insertItems(List<ShoppingListItemRow> rows) => database.batch(
    (batch) => batch.insertAll(database.shoppingListItems, rows),
  );

  Future<void> insertList(String name) => database
      .into(database.shoppingLists)
      .insert(ShoppingListsCompanion.insert(id: 'list', name: name));

  Matcher failsWith(List<String> texts) => throwsA(
    isA<TestFailure>().having(
      (failure) => failure.message,
      'message',
      stringContainsInOrder(texts),
    ),
  );

  group('expectListName', () {
    test('the planned name passes', () async {
      await insertList('Markt');

      await effects.expectListName('list', 'Markt');
    });

    test('the former name fails with both names and the device', () async {
      await insertList('Einkauf');

      await expectLater(
        effects.expectListName('list', 'Markt'),
        failsWith(['Markt', 'Einkauf', 'device a: the name of list list']),
      );
    });

    test('a missing list fails', () async {
      await expectLater(
        effects.expectListName('list', 'Markt'),
        failsWith(['Markt']),
      );
    });
  });

  group('expectListDeleted', () {
    test('a missing list passes', () => effects.expectListDeleted('list'));

    test('a list still present fails', () async {
      await insertList('Einkauf');

      await expectLater(
        effects.expectListDeleted('list'),
        failsWith(['device a: the lists after deleting list']),
      );
    });
  });

  group('expectItemsAdded', () {
    Future<void> expectAdded(List<NewShoppingItem> items) => effects
        .expectItemsAdded(items, listId: 'list', previousItemIds: {'milk'});

    setUp(() => insertItems([_milk]));

    test('the planned item passes next to an equal earlier one', () async {
      await insertItems([_milk.copyWith(id: 'new')]);

      await expectAdded([_newMilk]);
    });

    test('a missing item fails despite an equal earlier one', () async {
      await expectLater(expectAdded([_newMilk]), failsWith(['device a']));
    });

    test('one item too many fails', () async {
      await insertItems([
        _milk.copyWith(id: 'new'),
        _milk.copyWith(id: 'superfluous'),
      ]);

      await expectLater(expectAdded([_newMilk]), failsWith(['device a']));
    });

    test('two identical items need two new rows', () async {
      await insertItems([_milk.copyWith(id: 'first')]);

      await expectLater(
        expectAdded([_newMilk, _newMilk]),
        failsWith(['device a']),
      );

      await insertItems([_milk.copyWith(id: 'second')]);

      await expectAdded([_newMilk, _newMilk]);
    });

    for (final (description, row) in [
      ('another list', _milk.copyWith(scopeId: 'other list')),
      ('another name', _milk.copyWith(name: 'Sojamilch')),
      ('another quantity', _milk.copyWith(quantity: const Value(1))),
      ('no unit', _milk.copyWith(unit: const Value(null))),
      ('another category', _milk.copyWith(category: 'beverages')),
      ('a check mark', _milk.copyWith(checked: true)),
    ]) {
      test('a new item with $description fails', () async {
        await insertItems([row.copyWith(id: 'new')]);

        await expectLater(expectAdded([_newMilk]), failsWith(['device a']));
      });
    }
  });

  group('expectItemEdited', () {
    const edit = ShoppingItemEdit(
      name: 'Reis',
      quantity: 250,
      unitKey: 'gram',
      category: MarketCategory.grainsAndPasta,
    );
    final edited = _milk.copyWith(
      name: 'Reis',
      quantity: const Value(250),
      unit: const Value('gram'),
      category: 'grainsAndPasta',
    );

    test('all planned values pass', () async {
      await insertItems([edited]);

      await effects.expectItemEdited('milk', edit);
    });

    for (final (field, row) in [
      ('name', edited.copyWith(name: _milk.name)),
      ('quantity', edited.copyWith(quantity: Value(_milk.quantity))),
      ('unit', edited.copyWith(unit: Value(_milk.unit))),
      ('category', edited.copyWith(category: _milk.category)),
    ]) {
      test('an edit that left the $field unchanged fails', () async {
        await insertItems([row]);

        await expectLater(
          effects.expectItemEdited('milk', edit),
          failsWith(['device a: the values of item milk']),
        );
      });
    }
  });

  group('expectChecked', () {
    for (final checked in [true, false]) {
      test('the planned check mark $checked passes', () async {
        await insertItems([_milk.copyWith(checked: checked)]);

        await effects.expectChecked('milk', checked: checked);
      });

      test('a check mark that did not become $checked fails', () async {
        await insertItems([_milk.copyWith(checked: !checked)]);

        await expectLater(
          effects.expectChecked('milk', checked: checked),
          failsWith([
            '$checked',
            '${!checked}',
            'device a: the check mark of item milk',
          ]),
        );
      });
    }
  });

  group('expectItemsDeleted', () {
    test('only other items left passes', () async {
      await insertItems([_milk]);

      await effects.expectItemsDeleted(['bread', 'rice']);
    });

    test('one of the deleted items still present fails', () async {
      await insertItems([_milk]);

      await expectLater(
        effects.expectItemsDeleted(['bread', 'milk']),
        failsWith(['milk', 'device a: the items left after deleting']),
      );
    });
  });

  group('expectDeletionUndone', () {
    final bread = _milk.copyWith(id: 'bread', name: 'Brot', checked: true);

    Future<void> expectUndone(
      List<ShoppingListItemRow> deletedRows, {
      Set<String> listIds = const {'list'},
    }) => effects.expectDeletionUndone(
      [for (final row in deletedRows) shoppingItemOf(row, null)],
      previousListIds: listIds,
      previousItemIds: {'earlier'},
    );

    setUp(() => insertItems([_milk.copyWith(id: 'earlier')]));

    test('an item back under its old id passes with other values', () async {
      await insertItems([_milk.copyWith(name: 'Sojamilch')]);

      await expectUndone([_milk]);
    });

    test('an item created anew passes next to one with its old id', () async {
      await insertItems([_milk, bread.copyWith(id: 'new')]);

      await expectUndone([_milk, bread]);
    });

    test('a missing item fails despite an equal earlier one', () async {
      await insertItems([bread]);

      await expectLater(
        expectUndone([_milk, bread]),
        failsWith(['Milch', 'device a: the items created anew']),
      );
    });

    test('an item created anew without its check mark fails', () async {
      await insertItems([bread.copyWith(id: 'new', checked: false)]);

      await expectLater(expectUndone([bread]), failsWith(['device a']));
    });

    test('an item back under its old id and created anew fails', () async {
      await insertItems([_milk, _milk.copyWith(id: 'new')]);

      await expectLater(expectUndone([_milk]), failsWith(['device a']));
    });

    test('two identical items need two new rows', () async {
      final deletedRows = [_milk, _milk.copyWith(id: 'other milk')];
      await insertItems([_milk.copyWith(id: 'first')]);

      await expectLater(expectUndone(deletedRows), failsWith(['device a']));

      await insertItems([_milk.copyWith(id: 'second')]);

      await expectUndone(deletedRows);
    });

    test('nothing is expected if one of the lists is gone', () async {
      await expectUndone([_milk, bread.copyWith(scopeId: 'deleted list')]);
    });
  });

  group('category order', () {
    const order = [MarketCategory.fruits, MarketCategory.bakery];

    Future<void> insertOrder(List<String> categories) => database
        .into(database.shoppingCategoryOrders)
        .insert(
          ShoppingCategoryOrdersCompanion.insert(
            scopeId: 'personal',
            categories: categories,
          ),
        );

    test('the planned order passes', () async {
      await insertOrder(['fruits', 'bakery']);

      await effects.expectCategoryOrder(order);
    });

    test('another order fails', () async {
      await insertOrder(['bakery', 'fruits']);

      await expectLater(
        effects.expectCategoryOrder(order),
        failsWith(['device a: the category order after changing it']),
      );
    });

    test('a missing order fails', () async {
      await expectLater(
        effects.expectCategoryOrder(order),
        failsWith(['device a: the category order after changing it']),
      );
    });

    test('a reset order passes without a row and with an empty one', () async {
      await effects.expectCategoryOrderReset();

      await insertOrder([]);

      await effects.expectCategoryOrderReset();
    });

    test('an order still present after the reset fails', () async {
      await insertOrder(['fruits']);

      await expectLater(
        effects.expectCategoryOrderReset(),
        failsWith(['device a: the category order after resetting it']),
      );
    });
  });

  group('notes', () {
    Future<void> insertNote(Map<String, Object?> changes) =>
        const NoteDataType().createRecordIfMissing(
          database,
          scopeId: 'personal',
          recordId: 'note',
          fields: {'title': 'Note', 'color': 'red', 'weight': 2, ...changes},
          time: 1000,
        );
    Future<void> expectNote() => effects.expectNote(
      'note',
      title: 'Note',
      style: (color: 'red', weight: 2),
    );

    test('the planned values pass', () async {
      await insertNote(const {});

      await expectNote();
    });

    for (final changes in [
      {'title': 'Other'},
      {'color': null},
      {'weight': 0.5},
    ]) {
      test('a note with $changes fails', () async {
        await insertNote(changes);

        await expectLater(
          expectNote(),
          failsWith(['device a: the values of note note']),
        );
      });
    }

    test('a missing note fails', () async {
      await expectLater(expectNote(), failsWith(['device a']));
    });

    test('a deleted note has to be gone', () async {
      await effects.expectNoteDeleted('note');
      await insertNote(const {});

      await expectLater(
        effects.expectNoteDeleted('note'),
        failsWith(['device a: the notes after deleting note']),
      );
    });
  });

  group('account settings', () {
    Future<void> insertSettings() => database
        .into(database.accountSettings)
        .insert(
          AccountSettingsCompanion.insert(
            scopeId: 'personal',
            language: const Value('german'),
            sendErrorReports: const Value(true),
          ),
        );

    test('the planned values pass', () async {
      await insertSettings();

      await effects.expectLanguage(AppLanguage.german);
      await effects.expectSendErrorReports(true);
    });

    test('another language fails', () async {
      await insertSettings();

      await expectLater(
        effects.expectLanguage(AppLanguage.english),
        failsWith(['english', 'german', 'device a: the language']),
      );
    });

    test('another choice of error reports fails', () async {
      await insertSettings();

      await expectLater(
        effects.expectSendErrorReports(false),
        failsWith(['false', 'true', 'device a: the error reports']),
      );
    });

    test('missing settings fail', () async {
      await expectLater(
        effects.expectLanguage(AppLanguage.german),
        failsWith(['device a']),
      );
      await expectLater(
        effects.expectSendErrorReports(true),
        failsWith(['device a']),
      );
    });
  });
}
