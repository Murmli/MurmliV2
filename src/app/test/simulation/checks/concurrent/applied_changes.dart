import 'dart:convert';
import 'dart:math';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../device/device_snapshot.dart';
import '../../recording/sync_book.dart';
import '../expected_rows.dart';

/// What the final results of all commands demand of the server, in whatever
/// order it processed them. It uses no rule code of the app, whose errors it
/// would share.
class AppliedChanges {
  AppliedChanges();

  /// Later changes to one of the two leave the other as it is.
  factory AppliedChanges.copyOf(AppliedChanges other) => AppliedChanges()
    .._records.addAll({
      for (final MapEntry(:key, value: record) in other._records.entries)
        key: record.copy(),
    })
    .._ignored.addAll(other._ignored)
    .._personalScopeId = other._personalScopeId
    .._listTimes.addAll(other._listTimes)
    .._members.addAll(other._members);

  final _records = <RecordKey, _ChangedRecord>{};
  final _ignored = <({String writer, SyncRequestCommand command})>[];
  String? _personalScopeId;

  /// The time of the first answer that names each list, in their order.
  final _listTimes = <String, int>{};

  /// Rows by scope id and key.
  final _members = <String, Map<String, Map<String, Object?>>>{};

  /// Has to see the answers to all devices, also those they never received.
  void add(SyncExchange exchange, RecordedResponse response) {
    for (final result in response.results) {
      _addResult(result, writer: exchange.deviceName);
    }
    for (final block in response.scopes) {
      if (block.kind == personalKind) {
        _personalScopeId ??= block.scopeId;
      } else {
        _listTimes.putIfAbsent(block.scopeId, () => response.serverTime);
      }
      _members[block.scopeId] = {
        for (final member in block.members)
          '${block.scopeId}/${member.memberId}': memberRowOf(
            member,
            scopeId: block.scopeId,
          ),
      };
    }
  }

  /// Has to see the writes of the server in their order.
  void addServerWrite(RecordedResult result) =>
      _addResult(result, writer: serverWriter);

  void _addResult(RecordedResult result, {required String writer}) {
    final RecordedResult(:command, :status) = result;
    if (status == SyncResultStatus.applied) {
      _recordOf(command).add(command);
    } else if (status == SyncResultStatus.ignored) {
      _ignored.add((writer: writer, command: command));
    }
  }

  /// Expects a device that knows the final state.
  List<String> checkState(String deviceName, DeviceSnapshot snapshot) {
    _addFirstList();
    return [
      for (final difference in describeDifferences(
        firstName: deviceName,
        first: snapshot,
        secondName: 'the applied changes',
        second: _expect(snapshot),
      ))
        'final state: $difference',
    ];
  }

  List<String> checkIgnored() {
    _addFirstList();
    return [
      for (final (:writer, :command) in _ignored)
        if (!_isJustlyIgnored(command))
          'ignored: $writer: the server ignored command '
              '${command.id} (${command.kind} ${command.dataType} '
              '${command.recordId}) although it should have won',
    ];
  }

  _ChangedRecord _recordOf(SyncRequestCommand command) => _records.putIfAbsent((
    dataType: command.dataType,
    recordId: command.recordId,
  ), () => _ChangedRecord(command.scopeId));

  /// The server creates one list by itself, without a name. Which one it is
  /// shows only when no create of it was applied.
  void _addFirstList() {
    for (final MapEntry(key: listId, value: time) in _listTimes.entries) {
      final key = (dataType: shoppingList, recordId: listId);
      if (_records[key]?.creation == null) {
        final creation = SyncRequestCommand(
          id: 'creation of the first list',
          kind: 'create',
          scopeId: listId,
          dataType: shoppingList,
          recordId: listId,
          time: time,
          fields: const {'name': ''},
        );
        _recordOf(creation).add(creation);
        return;
      }
    }
  }

  /// Where equal times leave the order open, the result follows [snapshot].
  DeviceSnapshot _expect(DeviceSnapshot snapshot) {
    final expected = emptySnapshot();
    final scopes = {
      ?_personalScopeId: personalKind,
      for (final MapEntry(:key, value: record) in _records.entries)
        if (key.dataType == shoppingList && record.exists)
          record.scopeId: shoppingList,
    };
    for (final MapEntry(key: scopeId, value: kind) in scopes.entries) {
      expected[$SyncScopesTable.$name]![scopeId] = SyncScope(
        scopeId: scopeId,
        kind: kind,
      ).toJson();
      expected[$SyncMembersTable.$name]!.addAll(_members[scopeId] ?? const {});
    }
    for (final MapEntry(:key, value: record) in _records.entries) {
      if (!record.exists || !scopes.containsKey(record.scopeId)) {
        continue;
      }
      final table = tableOf(key.dataType);
      expected[table]![key.recordId] = record.expectRow(
        key,
        actual: snapshot[table]![key.recordId] ?? const {},
        // Every command of a run comes from the same account.
        changedBy: _ownMemberIdOf(record.scopeId),
      );
    }
    return expected;
  }

  String? _ownMemberIdOf(String scopeId) => [
    for (final member in (_members[scopeId] ?? const {}).values)
      if (member['isOwn'] == true) member['memberId']! as String,
  ].singleOrNull;

  bool _isJustlyIgnored(SyncRequestCommand command) {
    final record =
        _records[(dataType: command.dataType, recordId: command.recordId)];
    if (record?.creation == null) {
      return command.kind != 'create';
    }
    return record!.isDeleted ||
        command.kind != 'delete' && record.outdates(command);
  }
}

class _ChangedRecord {
  _ChangedRecord(this.scopeId);

  final String scopeId;
  final _changes = <SyncRequestCommand>[];
  SyncRequestCommand? creation;
  var isDeleted = false;

  _ChangedRecord copy() => _ChangedRecord(scopeId)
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
