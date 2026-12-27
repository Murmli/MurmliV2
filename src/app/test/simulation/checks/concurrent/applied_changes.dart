import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../device/device_snapshot.dart';
import '../../recording/sync_book.dart';
import '../expected_rows.dart';
import 'changed_record.dart';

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
    .._lostRecords.addAll(other._lostRecords)
    .._ignoredAtLostRecords.addAll(other._ignoredAtLostRecords)
    .._personalScopeId = other._personalScopeId
    .._profileRow = other._profileRow
    .._listTimes.addAll(other._listTimes)
    .._members.addAll(other._members);

  final _records = <RecordKey, ChangedRecord>{};
  final _ignored = <({String writer, SyncRequestCommand command})>[];

  /// The records created between the snapshot and the restore, also those
  /// deleted again.
  final _lostRecords = <RecordKey>{};

  /// By command id. A device that missed the answer gets the same result again,
  /// even once the record exists again.
  final _ignoredAtLostRecords = <String>{};
  String? _personalScopeId;

  /// From the first answer that names it: nothing changes it during a run.
  Map<String, Object?>? _profileRow;

  /// The time of the first answer that names each list, in their order.
  final _listTimes = <String, int>{};

  /// Rows by scope id and key.
  final _members = <String, Map<String, Map<String, Object?>>>{};

  /// The state after the server went back to [snapshot].
  AppliedChanges restoredTo(AppliedChanges snapshot) => AppliedChanges.copyOf(
    snapshot,
  ).._lostRecords.addAll(_createdRecords.difference(snapshot._createdRecords));

  /// Has to run after every answer was added that the server may have given
  /// before it created one of the lost records again.
  void forgetRecreatedRecords() => _lostRecords.removeAll(_createdRecords);

  /// Has to see the answers to all devices, also those they never received.
  void add(SyncExchange exchange, RecordedResponse response) {
    for (final result in response.results) {
      _addResult(result, writer: exchange.deviceName);
    }
    for (final block in response.scopes) {
      if (block.kind == personalKind) {
        _personalScopeId ??= block.scopeId;
        for (final record in block.records) {
          if (record.dataType == accountProfile) {
            _profileRow ??= rowOf(
              accountProfile,
              scopeId: block.scopeId,
              recordId: record.id,
              fields: record.fields! as Map<String, Object?>,
              createdAt: 0,
              changedAt: 0,
              changedBy: null,
            );
          }
        }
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
      if (command.kind != 'create' && _lostRecords.contains(_keyOf(command))) {
        _ignoredAtLostRecords.add(command.id);
      } else if (!_ignoredAtLostRecords.contains(command.id)) {
        _ignored.add((writer: writer, command: command));
      }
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

  RecordKey _keyOf(SyncRequestCommand command) =>
      (dataType: command.dataType, recordId: command.recordId);

  ChangedRecord _recordOf(SyncRequestCommand command) => _records.putIfAbsent(
    _keyOf(command),
    () => ChangedRecord(command.scopeId),
  );

  Set<RecordKey> get _createdRecords => {
    for (final MapEntry(:key, value: record) in _records.entries)
      if (record.creation != null) key,
    // No command creates the first list.
    for (final listId in _listTimes.keys)
      (dataType: shoppingList, recordId: listId),
  };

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
    if (_profileRow case final row?) {
      expected[tableOf(accountProfile)]![row['scopeId']! as String] = row;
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
    final record = _records[_keyOf(command)];
    if (record?.creation == null) {
      return command.kind != 'create';
    }
    return record!.isDeleted ||
        command.kind != 'delete' && record.outdates(command);
  }
}
