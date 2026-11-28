import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/sync_command_kind.dart';
import 'package:app/app/core/sync/sync_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';

void main() {
  const dataType = ShoppingCategoryOrderDataType();
  const scopeId = 'personal';
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  Future<List<List<Object>>> readOrders() async => [
    for (final order
        in await database.select(database.shoppingCategoryOrders).get())
      [order.scopeId, order.categories],
  ];

  Future<void> writeServerOrder(Map<String, Object?> fields) =>
      dataType.writeServerRecord(
        database,
        scopeId: scopeId,
        recordId: scopeId,
        fields: fields,
      );

  Future<void> createOrder(List<String> categories, {String? recordId}) =>
      dataType.createRecordIfMissing(
        database,
        scopeId: scopeId,
        recordId: recordId ?? scopeId,
        fields: {'categories': categories},
        time: 1000,
      );

  group('checkLimits', () {
    test('a create with an empty list and with unknown keys passes', () {
      dataType
        ..checkLimits(SyncCommandKind.create, {'categories': <String>[]})
        ..checkLimits(SyncCommandKind.create, {
          'categories': ['frozen', 'unknownCategory'],
        });
    });

    for (final (description, fields) in [
      ('without categories', <String, Object?>{}),
      ('with null categories', {'categories': null}),
      ('with categories that are no list', {'categories': 'frozen'}),
      (
        'with a key that is no text',
        {
          'categories': ['frozen', 1],
        },
      ),
      (
        'with a repeated key',
        {
          'categories': ['frozen', 'frozen'],
        },
      ),
    ]) {
      test('a create $description throws', () {
        expect(
          () => dataType.checkLimits(SyncCommandKind.create, fields),
          throwsA(isA<SyncLimitExceededException>()),
        );
      });
    }
  });

  group('writeServerRecord', () {
    test('a known order is replaced and keeps unknown keys', () async {
      await writeServerOrder({
        'categories': ['bakery'],
      });

      await writeServerOrder({
        'categories': ['unknownCategory', 'frozen'],
        'note': 'unknown',
      });

      expect(await readOrders(), [
        [
          scopeId,
          ['unknownCategory', 'frozen'],
        ],
      ]);
    });

    for (final (description, recordId, fields) in [
      (
        'an id that differs from its scope',
        'other',
        {
          'categories': ['frozen'],
        },
      ),
      ('missing categories', scopeId, <String, Object?>{}),
      (
        'a key that is no text',
        scopeId,
        {
          'categories': ['frozen', 1],
        },
      ),
    ]) {
      test('a record with $description throws a FormatException', () {
        expect(
          dataType.writeServerRecord(
            database,
            scopeId: scopeId,
            recordId: recordId,
            fields: fields,
          ),
          throwsFormatException,
        );
      });
    }
  });

  group('createRecordIfMissing', () {
    test('on an existing order replaces its categories', () async {
      await createOrder(['bakery']);

      await createOrder(['frozen']);

      expect(await readOrders(), [
        [
          scopeId,
          ['frozen'],
        ],
      ]);
    });

    test('with an id that differs from the scope creates nothing', () async {
      await createOrder(['frozen'], recordId: 'other');

      expect(await readOrders(), isEmpty);
    });
  });

  group('updateRecordIfPresent', () {
    test('without an order creates nothing', () async {
      await dataType.updateRecordIfPresent(
        database,
        scopeId: scopeId,
        recordId: scopeId,
        fields: {
          'categories': ['frozen'],
        },
        time: 1000,
      );

      expect(await readOrders(), isEmpty);
    });
  });

  group('deleteRecord', () {
    test('removes the order of the scope', () async {
      await createOrder(['frozen']);

      await dataType.deleteRecord(
        database,
        scopeId: scopeId,
        recordId: scopeId,
      );

      expect(await readOrders(), isEmpty);
    });
  });
}
