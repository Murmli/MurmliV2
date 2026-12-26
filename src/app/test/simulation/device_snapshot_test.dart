import 'package:flutter_test/flutter_test.dart';

import 'device/device_snapshot.dart';
import 'notes/note_data_type.dart';

List<String> _compare(DeviceSnapshot first, DeviceSnapshot second) =>
    describeDifferences(
      firstName: 'a',
      first: first,
      secondName: 'b',
      second: second,
    );

void main() {
  test('every table of the database is read or left out on purpose', () async {
    final database = openDeviceDatabase();
    addTearDown(database.close);

    await expectLater(readDeviceSnapshot(database), completes);
  });

  test('a table the app does not know cannot go unnoticed', () async {
    final database = openDeviceDatabase();
    addTearDown(database.close);
    await database.customStatement('CREATE TABLE unnoticed (id TEXT)');

    await expectLater(
      readDeviceSnapshot(database),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('unnoticed'),
        ),
      ),
    );
  });

  group('describeDifferences', () {
    test('equal states with rows in another order give no difference', () {
      expect(
        _compare(
          {
            'shoppingListItems': {
              '1': {'name': 'Milch'},
              '2': {'name': 'Brot'},
            },
            'shoppingCategoryOrders': {
              'scope': {
                'categories': ['dairy', 'bakery'],
              },
            },
          },
          {
            'shoppingCategoryOrders': {
              'scope': {
                'categories': ['dairy', 'bakery'],
              },
            },
            'shoppingListItems': {
              '2': {'name': 'Brot'},
              '1': {'name': 'Milch'},
            },
          },
        ),
        isEmpty,
      );
    });

    test('a changed field names table, record, field and both values', () {
      expect(
        _compare(
          {
            'shoppingListItems': {
              '1': {'name': 'Milch', 'checked': false},
            },
          },
          {
            'shoppingListItems': {
              '1': {'name': 'Brot', 'checked': false},
            },
          },
        ),
        ['shoppingListItems 1.name: a has "Milch", b has "Brot"'],
      );
    });

    test('a record of one device names the device without it', () {
      expect(
        _compare(
          {
            'shoppingLists': {
              '1': {'name': 'Einkauf'},
            },
          },
          {
            'shoppingLists': {
              '2': {'name': 'Markt'},
            },
          },
        ),
        ['shoppingLists 1: missing on b', 'shoppingLists 2: missing on a'],
      );
    });
  });
}
