import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../device/device_snapshot.dart';
import '../recording/sync_book.dart';
import 'expected_rows.dart';

/// The state of the server that the rules of the sync demand after the applied
/// exchanges. It uses no rule code of the app, whose errors it would share.
class ExpectedState {
  ExpectedState();

  /// Later changes to one of the two leave the other as it is.
  factory ExpectedState.copyOf(ExpectedState other) => ExpectedState()
    .._scopes.addAll({
      for (final MapEntry(key: scopeId, value: scope) in other._scopes.entries)
        scopeId: scope.copy(),
    })
    .._deletedRecords.addAll(other._deletedRecords)
    .._processedCommandIds.addAll(other._processedCommandIds)
    .._hasSeenFirstList = other._hasSeenFirstList;

  final _scopes = <String, _ExpectedScope>{};
  final _deletedRecords = <RecordKey>{};
  final _processedCommandIds = <String>{};
  var _hasSeenFirstList = false;

  /// Has to see every exchange of all devices in their order.
  void apply(SyncExchange exchange) {
    final response = exchange.response;
    if (response == null) {
      return;
    }
    for (final result in response.results) {
      _applyResult(result, writer: exchange.deviceName);
    }
    for (final block in response.scopes) {
      _readBlock(block, exchange.deviceName, response.serverTime);
    }
  }

  /// Has to see every write of the server right after the exchanges that ended
  /// before it.
  void applyServerWrite(RecordedResult result) =>
      _applyResult(result, writer: serverWriter);

  DeviceSnapshot snapshot() {
    final snapshot = emptySnapshot();
    for (final MapEntry(key: scopeId, value: scope) in _scopes.entries) {
      snapshot[$SyncScopesTable.$name]![scopeId] = SyncScope(
        scopeId: scopeId,
        kind: scope.kind,
      ).toJson();
      final members = scope.members ?? const {};
      for (final MapEntry(key: memberId, value: member) in members.entries) {
        snapshot[$SyncMembersTable.$name]!['$scopeId/$memberId'] = member;
      }
      final ownMemberId = [
        for (final MapEntry(key: memberId, value: member) in members.entries)
          if (member['isOwn'] == true) memberId,
      ].singleOrNull;
      for (final MapEntry(:key, value: record) in scope.records.entries) {
        snapshot[tableOf(key.dataType)]![key.recordId] = rowOf(
          key.dataType,
          scopeId: scopeId,
          recordId: key.recordId,
          fields: record.fields,
          createdAt: record.createdAt,
          changedAt: record.changedAt,
          // Every command of a run comes from the same account.
          changedBy: ownMemberId,
        );
      }
    }
    return snapshot;
  }

  void _applyResult(RecordedResult result, {required String writer}) {
    final RecordedResult(:command, :status) = result;
    final isApplied = status == SyncResultStatus.applied;
    if (!isApplied && status != SyncResultStatus.ignored ||
        !_processedCommandIds.add(command.id)) {
      return;
    }
    if (isApplied) {
      _applyCommand(command);
    } else if (_shouldWin(command)) {
      fail(
        '$writer: the server ignored command ${command.id} '
        '(${command.kind} ${command.dataType} ${command.recordId}) although '
        'it should have won',
      );
    }
  }

  bool _shouldWin(SyncRequestCommand command) {
    final key = (dataType: command.dataType, recordId: command.recordId);
    if (_deletedRecords.contains(key)) {
      return false;
    }
    final scope = _scopes[command.scopeId];
    if (scope == null) {
      return command.dataType == shoppingList && command.kind == 'create';
    }
    final record = scope.records[key];
    return switch (command.kind) {
      'create' => record == null || record.isChangedBy(command),
      'setFields' => record != null && record.isChangedBy(command),
      'delete' => record != null,
      _ => throw StateError('Unknown command kind ${command.kind}'),
    };
  }

  void _applyCommand(SyncRequestCommand command) {
    final key = (dataType: command.dataType, recordId: command.recordId);
    if (_deletedRecords.contains(key)) {
      return;
    }
    final isList = command.dataType == shoppingList;
    if (isList && command.kind == 'create') {
      _scopes.putIfAbsent(
        command.scopeId,
        () => _ExpectedScope(kind: shoppingList),
      );
    }
    final records = _scopes[command.scopeId]?.records;
    if (records == null) {
      return;
    }
    switch (command.kind) {
      case 'create':
        if (records[key] case final record?) {
          record.takeOver(command);
        } else {
          records[key] = _ExpectedRecord.create(command);
        }
      case 'setFields':
        records[key]?.takeOver(command);
      case 'delete':
        _deletedRecords.add(key);
        records.remove(key);
        if (isList) {
          _scopes.remove(command.scopeId);
        }
      default:
        throw StateError('Unknown command kind ${command.kind}');
    }
  }

  void _readBlock(SyncScopeBlock block, String deviceName, int serverTime) {
    final scope = _scopes[block.scopeId] ??= _scopeWithoutCommand(
      block,
      deviceName,
      serverTime,
    );
    if (block.kind != scope.kind) {
      fail(
        'The response to $deviceName calls the scope ${block.scopeId} '
        '${block.kind} instead of ${scope.kind}',
      );
    }
    _readProfile(block, scope);
    for (final record in block.records) {
      if (!scope.records.containsKey((
        dataType: record.dataType,
        recordId: record.id,
      ))) {
        fail(
          'The response to $deviceName names the unknown record '
          '${record.dataType} ${record.id} in the scope ${block.scopeId}',
        );
      }
    }
    final members = {
      for (final member in block.members)
        member.memberId: memberRowOf(member, scopeId: block.scopeId),
    };
    final differences = describeDifferences(
      firstName: 'an earlier response',
      first: {'members': scope.members ??= members},
      secondName: 'the response to $deviceName',
      second: {'members': members},
    );
    if (differences.isNotEmpty) {
      fail(['The members of a scope changed:', ...differences].join('\n'));
    }
  }

  /// Nothing changes the name during a run, so the first answer that names the
  /// profile holds for all later ones.
  void _readProfile(SyncScopeBlock block, _ExpectedScope scope) {
    if (scope.kind != personalKind) {
      return;
    }
    for (final record in block.records) {
      if (record.dataType == accountProfile && record.id == block.scopeId) {
        scope.records.putIfAbsent(
          (dataType: accountProfile, recordId: record.id),
          () => _ExpectedRecord.profile(record.fields! as Map<String, Object?>),
        );
      }
    }
  }

  /// The server creates only the personal scope with the profile and the first
  /// list by itself.
  _ExpectedScope _scopeWithoutCommand(
    SyncScopeBlock block,
    String deviceName,
    int serverTime,
  ) {
    final isPersonal =
        block.kind == personalKind &&
        _scopes.values.every((scope) => scope.kind != personalKind);
    final isFirstList =
        !_hasSeenFirstList &&
        switch (block.records) {
          [
            SyncRecord(dataType: shoppingList, :final id, fields: {'name': ''}),
          ] =>
            block.kind == shoppingList && id == block.scopeId,
          _ => false,
        };
    if (isPersonal) {
      return _ExpectedScope(kind: personalKind);
    }
    if (!isFirstList) {
      fail(
        'The response to $deviceName names the unknown scope '
        '${block.scopeId} (${block.kind})',
      );
    }
    _hasSeenFirstList = true;
    return _ExpectedScope(kind: shoppingList)
      ..records[(dataType: shoppingList, recordId: block.scopeId)] =
          _ExpectedRecord.firstList(createdAt: serverTime);
  }
}

class _ExpectedScope {
  _ExpectedScope({required this.kind});

  final String kind;

  /// Rows by member id, null until a response names them.
  Map<String, Map<String, Object?>>? members;

  final records = <RecordKey, _ExpectedRecord>{};

  _ExpectedScope copy() => _ExpectedScope(kind: kind)
    // Never changed once a response named them.
    ..members = members
    ..records.addAll({
      for (final MapEntry(:key, value: record) in records.entries)
        key: _ExpectedRecord.copyOf(record),
    });
}

class _ExpectedRecord {
  /// A field no group contains counts only here, like the language of an item.
  _ExpectedRecord.create(SyncRequestCommand command)
    : fields = {...?command.fields},
      createdAt = command.time,
      changedAt = command.time {
    takeOver(command);
  }

  /// The server writes the empty name with its own time, so older renames lose.
  _ExpectedRecord.firstList({required this.createdAt})
    : fields = {'name': ''},
      changedAt = createdAt {
    _groupTimes['name'] = createdAt;
  }

  _ExpectedRecord.profile(this.fields) : createdAt = 0, changedAt = 0;

  _ExpectedRecord.copyOf(_ExpectedRecord other)
    : fields = {...other.fields},
      createdAt = other.createdAt,
      changedAt = other.changedAt {
    _groupTimes.addAll(other._groupTimes);
  }

  final Map<String, Object?> fields;
  final int createdAt;
  int changedAt;

  /// By the first field of the group. A missing group was never written.
  final _groupTimes = <String, int>{};

  bool isChangedBy(SyncRequestCommand command) =>
      winningGroups(command).isNotEmpty || serverFieldsIn(command).isNotEmpty;

  List<List<String>> winningGroups(SyncRequestCommand command) {
    final sent = command.fields ?? const {};
    return [
      for (final group in fieldGroupsOf(command.dataType))
        if (group.any(sent.containsKey) &&
            command.time >= (_groupTimes[group.first] ?? 0))
          group,
    ];
  }

  void takeOver(SyncRequestCommand command) {
    final sent = command.fields ?? const {};
    for (final group in winningGroups(command)) {
      for (final field in group) {
        fields[field] = sent[field];
      }
      _groupTimes[group.first] = command.time;
      changedAt = command.time;
    }
    fields.addAll(serverFieldsIn(command));
  }
}
