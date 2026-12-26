import 'dart:convert';
import 'dart:math';

import 'package:app/app/core/sync/protocol/sync_request.dart';

import '../expected_rows.dart';

class ChangedRecord {
  ChangedRecord(this.scopeId);

  final String scopeId;
  final _changes = <SyncRequestCommand>[];
  SyncRequestCommand? creation;
  var isDeleted = false;

  ChangedRecord copy() => ChangedRecord(scopeId)
    .._changes.addAll(_changes)
    ..creation = creation
    ..isDeleted = isDeleted;

  bool get exists => creation != null && !isDeleted;

  void add(SyncRequestCommand command) {
    if (command.kind == 'delete') {
      isDeleted = true;
      return;
    }
    if (command.kind == 'create') {
      creation ??= command;
    }
    _changes.add(command);
  }

  bool outdates(SyncRequestCommand command) =>
      serverFieldsIn(command).isEmpty &&
      _groupsIn(command).every(
        (group) =>
            _changesOf(group).any((change) => change.time > command.time),
      );

  Map<String, Object?> expectRow(
    RecordKey key, {
    required Map<String, Object?> actual,
    required String? changedBy,
  }) {
    final times = {for (final change in _changes) change.time};
    final changedAt = actual['changedAt'];
    Map<String, Object?> rowWith(Map<String, Object?> fields) => rowOf(
      key.dataType,
      scopeId: scopeId,
      recordId: key.recordId,
      fields: fields,
      createdAt: creation!.time,
      // That of the change the server processed last.
      changedAt: times.contains(changedAt)
          ? changedAt! as int
          : times.reduce(max),
      changedBy: changedBy,
    );

    final fields = {...?creation!.fields};
    for (final group in fieldGroupsOf(key.dataType)) {
      final newest = [
        for (final change in _newestChangesOf(group))
          {for (final field in group) field: change.fields![field]},
      ];
      if (newest.isEmpty) {
        continue;
      }
      fields.addAll(
        newest.firstWhere((values) {
          final row = rowWith({...fields, ...values});
          return group.every(
            (field) => jsonEncode(row[field]) == jsonEncode(actual[field]),
          );
        }, orElse: () => newest.last),
      );
    }
    _changes.map(serverFieldsIn).forEach(fields.addAll);
    return rowWith(fields);
  }

  Iterable<List<String>> _groupsIn(SyncRequestCommand command) => fieldGroupsOf(
    command.dataType,
  ).where((group) => group.any((command.fields ?? const {}).containsKey));

  Iterable<SyncRequestCommand> _changesOf(List<String> group) => _changes.where(
    (change) => group.any((change.fields ?? const {}).containsKey),
  );

  Iterable<SyncRequestCommand> _newestChangesOf(List<String> group) {
    final changes = _changesOf(group);
    if (changes.isEmpty) {
      return const [];
    }
    final newestTime = changes.map((change) => change.time).reduce(max);
    return changes.where((change) => change.time == newestTime);
  }
}
