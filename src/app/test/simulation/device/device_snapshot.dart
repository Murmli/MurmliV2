import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:app/app/features/shopping_list/models/writing/held_shopping_write.dart';
import 'package:drift/drift.dart';

import '../notes/note_data_type.dart';
import '../notes/note_row.dart';

/// Table, primary key, row.
typedef DeviceSnapshot = Map<String, Map<String, Map<String, Object?>>>;

/// By field of the account settings, the values that apply only on this device.
typedef SettingsOverrides = Map<String, Object>;

// Left out: sync_commands and sync_notices have checks of their own, the others
// belong to the device and never reach another one.
Set<TableInfo<Table, Object?>> _leftOutTables(AppDatabase database) => {
  database.syncCommands,
  database.syncNotices,
  database.syncStates,
  database.shoppingListItemRecipes,
  database.accountSettingsReconciliations,
  database.accountSettingsOverrides,
  database.creditSnapshots,
  database.purchaseReports,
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
    database.accountProfiles.actualTableName: {
      for (final row in await database.select(database.accountProfiles).get())
        row.scopeId: row.toJson(),
    },
    database.accountStatuses.actualTableName: {
      for (final row in await database.select(database.accountStatuses).get())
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
    notesTable: {
      for (final note in await readNotes(database)) note.id: note.toJson(),
    },
  };
  final readOrLeftOut = {
    ...snapshot.keys,
    for (final table in _leftOutTables(database)) table.actualTableName,
  };
  // Unlike allTables, the schema also names the tables the app does not know.
  final schema = await database
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%'",
      )
      .get();
  final unknown = {
    for (final row in schema)
      if (row.read<String>('name') case final table
          when !readOrLeftOut.contains(table))
        table,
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

/// Without the rows that taking back [heldWrite] may change.
DeviceSnapshot withoutHeldWrite(
  DeviceSnapshot snapshot,
  HeldShoppingWrite heldWrite,
) {
  final itemIds = {for (final item in heldWrite.itemsBefore) item.id};
  return {
    for (final MapEntry(key: table, value: rows) in snapshot.entries)
      table: {
        for (final MapEntry(key: id, value: row) in rows.entries)
          if (!(table == $SyncCommandsTable.$name &&
                  heldWrite.commandIds.contains(id)) &&
              !(table == $ShoppingListItemsTable.$name && itemIds.contains(id)))
            id: row,
      },
  };
}

/// Null while the device does not know what its account may do.
Future<bool?> readMayWrite(AppDatabase database) async =>
    (await database.select(database.accountStatuses).getSingleOrNull())
        ?.mayWrite;

Future<SettingsOverrides> readSettingsOverrides(AppDatabase database) async {
  final row = await database
      .select(database.accountSettingsOverrides)
      .getSingleOrNull();
  return {
    accountSettingsLanguageField: ?row?.language,
    accountSettingsSendErrorReportsField: ?row?.sendErrorReports,
  };
}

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
