import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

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

  Future<void> createOrder(Object? categories, {String? recordId}) =>
      dataType.createRecordIfMissing(
        database,
        scopeId: scopeId,
        recordId: recordId ?? scopeId,
        fields: {'categories': categories},
        time: 1000,
      );

  group('checkLimits', () {
    for (final (description, categories) in [
      ('an empty list', <String>[]),
      ('a list with a known key', ['dairy']),
      ('a list with unknown keys', ['frozen', 'unknownCategory']),
    ]) {
      test('a create with $description passes', () {
        dataType.checkLimits(SyncCommandKind.create, {
          'categories': categories,
        });
      });
    }

    test('a setFields with unknown keys passes', () {
      dataType.checkLimits(SyncCommandKind.setFields, {
        'categories': ['unknownCategory', 'frozen'],
      });
    });

    for (final (description, fields) in [
      ('without categories', <String, Object?>{}),
      ('with null categories', {'categories': null}),
      ('with categories that are no list', {'categories': 'dairy'}),
      (
        'with a key that is no text',
        {
          'categories': [42],
        },
      ),
      (
        'with a repeated key',
        {
          'categories': ['dairy', 'dairy'],
        },
      ),
    ]) {
      test('a create $description throws for categories', () {
        expect(
          () => dataType.checkLimits(SyncCommandKind.create, fields),
          throwsA(
            isA<SyncLimitExceededException>().having(
              (exception) => exception.field,
              'field',
              'categories',
            ),
          ),
        );
      });
    }

    test('a setFields with a repeated key throws for categories', () {
      expect(
        () => dataType.checkLimits(SyncCommandKind.setFields, {
          'categories': ['dairy', 'dairy'],
        }),
        throwsA(isA<SyncLimitExceededException>()),
      );
    });
  });

  group('writeServerRecord', () {
    test('a known order is replaced and keeps unknown keys', () async {
      await writeServerOrder({
        'categories': ['bakery'],
      });

      await writeServerOrder({
        'categories': ['toys', 'dairy'],
        'note': 'unknown',
      });

      expect(await readOrders(), [
        [
          scopeId,
          ['toys', 'dairy'],
        ],
      ]);
    });

    for (final (description, recordId, fields) in [
      (
        'an id that differs from its scope',
        'other',
        {
          'categories': ['dairy'],
        },
      ),
      ('missing categories', scopeId, <String, Object?>{}),
      (
        'a key that is no text',
        scopeId,
        {
          'categories': ['dairy', 42],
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

      await createOrder(['dairy']);

      expect(await readOrders(), [
        [
          scopeId,
          ['dairy'],
        ],
      ]);
    });

    test('with an id that differs from the scope creates nothing', () async {
      await createOrder(['dairy'], recordId: 'other');

      expect(await readOrders(), isEmpty);
    });

    test('with categories that are no list creates nothing and does not '
        'throw', () async {
      await createOrder('dairy');

      expect(await readOrders(), isEmpty);
    });
  });

  group('updateRecordIfPresent', () {
    Future<void> updateOrder(Object? categories) =>
        dataType.updateRecordIfPresent(
          database,
          scopeId: scopeId,
          recordId: scopeId,
          fields: {'categories': categories},
          time: 1000,
        );

    test('without an order creates nothing', () async {
      await updateOrder(['dairy']);

      expect(await readOrders(), isEmpty);
    });

    test('with categories that are no list changes nothing and does not '
        'throw', () async {
      await createOrder(['bakery']);

      await updateOrder('dairy');

      expect(await readOrders(), [
        [
          scopeId,
          ['bakery'],
        ],
      ]);
    });
  });

  group('deleteRecord', () {
    test('removes the order of the scope', () async {
      await createOrder(['dairy']);

      await dataType.deleteRecord(
        database,
        scopeId: scopeId,
        recordId: scopeId,
      );

      expect(await readOrders(), isEmpty);
    });
  });
}
