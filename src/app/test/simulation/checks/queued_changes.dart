import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';

import '../device/device_snapshot.dart';
import 'expected_rows.dart';

/// What a device shows that has [basis] from the server and [queue] still to
/// send: its own changes apply in their order, whatever their time.
DeviceSnapshot withQueuedChanges(
  DeviceSnapshot basis,
  List<SyncCommand> queue,
) {
  final snapshot = {
    for (final MapEntry(key: table, value: rows) in basis.entries)
      table: {...rows},
  };
  final ordered = [...queue]
    ..sort((first, second) => first.sequence.compareTo(second.sequence));
  for (final command in ordered) {
    _apply(command, snapshot);
  }
  return snapshot;
}

void _apply(SyncCommand command, DeviceSnapshot snapshot) {
  final SyncCommand(:dataType, :scopeId, :recordId, :time) = command;
  final fields = switch (command.fields) {
    final fields? => jsonDecode(fields) as Map<String, Object?>,
    null => const <String, Object?>{},
  };
  final rows = snapshot[tableOf(dataType)]!;
  final row = rows[recordId];
  switch (command.kind) {
    case 'create':
      if (row == null) {
        rows[recordId] = rowOf(
          dataType,
          scopeId: scopeId,
          recordId: recordId,
          fields: fields,
          createdAt: time,
          changedAt: time,
          changedBy: _ownMemberIdOf(scopeId, snapshot),
        );
      } else if (isSingleton(dataType)) {
        rows[recordId] = {...row, ..._sentGroups(dataType, fields)};
      }
      if (dataType == shoppingList) {
        snapshot[$SyncScopesTable.$name]!.putIfAbsent(
          scopeId,
          () => SyncScope(scopeId: scopeId, kind: shoppingList).toJson(),
        );
      }
    case 'setFields':
      if (row != null) {
        rows[recordId] = {
          ...row,
          ..._sentGroups(dataType, fields),
          if (dataType == shoppingListItem) ...{
            'changedAt': time,
            'changedBy': _ownMemberIdOf(scopeId, snapshot),
          },
        };
      }
    case 'delete':
      rows.remove(recordId);
      if (dataType == shoppingList) {
        snapshot[$SyncScopesTable.$name]!.remove(scopeId);
        for (final table in [
          $SyncMembersTable.$name,
          $ShoppingListItemsTable.$name,
        ]) {
          snapshot[table]!.removeWhere((_, row) => row['scopeId'] == scopeId);
        }
      }
    default:
      throw StateError('Unknown command kind ${command.kind}');
  }
}

String? _ownMemberIdOf(String scopeId, DeviceSnapshot snapshot) => [
  for (final member in snapshot[$SyncMembersTable.$name]!.values)
    if (member['scopeId'] == scopeId && member['isOwn'] == true)
      member['memberId']! as String,
].singleOrNull;

Map<String, Object?> _sentGroups(
  String dataType,
  Map<String, Object?> fields,
) => {
  for (final field in fieldGroupsOf(dataType).expand((group) => group))
    if (fields.containsKey(field))
      field: switch (fields[field]) {
        final num number => number.toDouble(),
        final value => value,
      },
};
