import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:drift/drift.dart';

/// Table, primary key, row.
typedef DeviceSnapshot = Map<String, Map<String, Map<String, Object?>>>;

// Left out: sync_commands and sync_notices have checks of their own, the other
// three belong to the device and never reach another one.
Set<TableInfo<Table, Object?>> _leftOutTables(AppDatabase database) => {
  database.syncCommands,
  database.syncNotices,
  database.syncStates,
  database.shoppingListItemRecipes,
  database.accountSettingsReconciliations,
};

Future<DeviceSnapshot> readDeviceSnapshot(AppDatabase database) async {
  final snapshot = {
    database.shoppingLists.actualTableName: {
      for (final row in await database.select(database.shoppingLists).get())
        row.id: row.toJson(),
    },
    database.shoppingListItems.actualTableName: {
      for (final row in await database.select(database.shoppingListItems).get())
        row.id: row.toJson(),
    },
    database.shoppingCategoryOrders.actualTableName: {
      for (final row
          in await database.select(database.shoppingCategoryOrders).get())
        row.scopeId: row.toJson(),
    },
    database.accountSettings.actualTableName: {
      for (final row in await database.select(database.accountSettings).get())
        row.scopeId: row.toJson(),
    },
    database.syncScopes.actualTableName: {
      for (final row in await database.select(database.syncScopes).get())
        row.scopeId: row.toJson(),
    },
    database.syncMembers.actualTableName: {
      for (final row in await database.select(database.syncMembers).get())
        '${row.scopeId}/${row.memberId}': row.toJson(),
    },
  };
  final unknown = {
    for (final table in database.allTables)
      if (!_leftOutTables(database).contains(table) &&
          !snapshot.containsKey(table.actualTableName))
        table.actualTableName,
  };
  if (unknown.isNotEmpty) {
    throw StateError('The snapshot neither reads nor leaves out $unknown.');
  }
  return snapshot;
}

/// The snapshot and what never leaves the device. Only the hash of the token is
/// kept, so that no failure output can contain it.
Future<DeviceSnapshot> readLocalData(AppDatabase database) async => {
  ...await readDeviceSnapshot(database),
  database.syncCommands.actualTableName: {
    for (final row in await database.select(database.syncCommands).get())
      row.id: row.toJson(),
  },
  database.syncStates.actualTableName: {
    for (final row in await database.select(database.syncStates).get())
      '${row.id}': {...row.toJson(), 'token': row.token.hashCode},
  },
  database.syncNotices.actualTableName: {
    for (final row in await database.select(database.syncNotices).get())
      '${row.id}': row.toJson(),
  },
};

List<String> describeDifferences({
  required String firstName,
  required DeviceSnapshot first,
  required String secondName,
  required DeviceSnapshot second,
}) {
  final lines = <String>[];
  for (final table in {...first.keys, ...second.keys}) {
    final firstRows = first[table] ?? const {};
    final secondRows = second[table] ?? const {};
    for (final key in {...firstRows.keys, ...secondRows.keys}) {
      final firstRow = firstRows[key];
      final secondRow = secondRows[key];
      if (firstRow == null || secondRow == null) {
        final deviceWithout = firstRow == null ? firstName : secondName;
        lines.add('$table $key: missing on $deviceWithout');
        continue;
      }
      for (final field in {...firstRow.keys, ...secondRow.keys}) {
        final firstValue = jsonEncode(firstRow[field]);
        final secondValue = jsonEncode(secondRow[field]);
        if (firstValue != secondValue) {
          lines.add(
            '$table $key.$field: $firstName has $firstValue, '
            '$secondName has $secondValue',
          );
        }
      }
    }
  }
  return lines..sort();
}
