import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../device/device_snapshot.dart';
import '../../recording/membership/membership_operation.dart';
import '../../recording/order/event_span.dart';
import '../../recording/sync_book.dart';
import '../expected_rows.dart';
import '../membership/expected_membership.dart';
import 'changed_record.dart';

/// With [targetExisted] an earlier result of the same answer proves that the
/// record had been created.
typedef _IgnoredCommand = ({
  String writer,
  SyncRequestCommand command,
  EventSpan? span,
  bool targetExisted,
});

/// What the final results of the commands of all users demand of the server, in
/// whatever order it processed them. It uses no rule code of the app, whose
/// errors it would share.
class AppliedChanges {
  AppliedChanges();

  /// Later changes to one of the two leave the other as it is.
  factory AppliedChanges.copyOf(AppliedChanges other) => AppliedChanges()
    .._records.addAll({
      for (final MapEntry(:key, value: record) in other._records.entries)
        key: record.copy(),
    })
    .._ignored.addAll(other._ignored)
    .._lostRecords.addAll(other._lostRecords);

  final _records = <RecordKey, ChangedRecord>{};
  final _ignored = <_IgnoredCommand>[];

  /// The records created between the snapshot and the restore, also those
  /// deleted again.
  final _lostRecords = <RecordKey>{};

  /// The state after the server went back to [snapshot].
  AppliedChanges restoredTo(AppliedChanges snapshot) => AppliedChanges.copyOf(
    snapshot,
  ).._lostRecords.addAll(_createdRecords.difference(snapshot._createdRecords));

  /// Has to run after every answer was added that the server may have given
  /// before it created one of the lost records again.
  void forgetRecreatedRecords() => _lostRecords.removeAll(_createdRecords);

  /// Has to see the answers to all devices, also those they never received, in
  /// the order in which they ended.
  void add(SyncExchange exchange, RecordedResponse response) {
    final createdKeys = <RecordKey>{};
    for (final result in response.results) {
      final RecordedResult(:command, :status) = result;
      // The answer with the decision counts.
      if (!result.isRepetition) {
        _addResult(
          result,
          writer: exchange.deviceName,
          userName: exchange.userName,
          span: exchange.span,
          targetExisted: createdKeys.contains(_keyOf(command)),
        );
      }
      if (command.kind == 'create' && status == SyncResultStatus.applied) {
        createdKeys.add(_keyOf(command));
      }
    }
  }

  /// The server creates one list of each account by itself, without a name. Has
  /// to run once [add] saw every create of a list the answer names.
  void addFirstLists(SyncExchange exchange, RecordedResponse response) {
    for (final block in response.scopes) {
      final creation = SyncRequestCommand(
        id: 'creation of the first list',
        kind: 'create',
        scopeId: block.scopeId,
        dataType: shoppingList,
        recordId: block.scopeId,
        time: response.serverTime,
        fields: const {'name': ''},
      );
      if (block.kind == shoppingList &&
          _records[_keyOf(creation)]?.creation == null) {
        _recordOf(creation).add((
          command: creation,
          userName: exchange.userName,
          span: exchange.span,
        ));
      }
    }
  }

  /// Has to see the writes of the server in their order.
  void addServerWrite(RecordedResult result, {required String userName}) =>
      _addResult(
        result,
        writer: serverWriter,
        userName: userName,
        span: null,
        targetExisted: false,
      );

  /// Whether an item of the list names the user when the server processes the
  /// [operation], or without one while no request is open.
  EntryReference referenceTo(
    String listId,
    String userName,
    MembershipOperation? operation,
  ) {
    final references = {
      for (final MapEntry(:key, value: record) in _records.entries)
        // The list itself names nobody.
        if (key.dataType == shoppingListItem && record.scopeId == listId)
          record.referenceTo(userName, span: operation?.span),
    };
    return references.contains(EntryReference.certain)
        ? EntryReference.certain
        : references.contains(EntryReference.possible)
        ? EntryReference.possible
        : EntryReference.none;
  }

  /// Forgets the scopes that ended with the account of the user. What remains
  /// of the account belongs to [formerName] from now on. No restore may follow,
  /// because it would bring the account back.
  void endAccount(
    String userName, {
    required Set<String> endedScopeIds,
    required String formerName,
  }) {
    _records.removeWhere((_, record) => endedScopeIds.contains(record.scopeId));
    _ignored.removeWhere(
      (ignored) => endedScopeIds.contains(ignored.command.scopeId),
    );
    for (final record in _records.values) {
      record.replaceUser(userName, by: formerName);
    }
  }

  void _addResult(
    RecordedResult result, {
    required String writer,
    required String userName,
    required EventSpan? span,
    required bool targetExisted,
  }) {
    final RecordedResult(:command, :status) = result;
    if (status == SyncResultStatus.applied) {
      _recordOf(command)
          .add((command: command, userName: userName, span: span));
    } else if (status == SyncResultStatus.ignored &&
        (command.kind == 'create' ||
            targetExisted ||
            !_lostRecords.contains(_keyOf(command)))) {
      _ignored.add((
        writer: writer,
        command: command,
        span: span,
        targetExisted: targetExisted,
      ));
    }
  }

  /// Expects a device that knows the final state. The [scopes] are what its user
  /// has to see besides the records.
  List<String> checkState(
    String deviceName,
    DeviceSnapshot snapshot, {
    required DeviceSnapshot scopes,
    required String? Function(String userName, {required String listId})
    memberIdOf,
  }) => [
    for (final difference in describeDifferences(
      firstName: deviceName,
      first: snapshot,
      secondName: 'the applied changes',
      second: _expect(snapshot, scopes: scopes, memberIdOf: memberIdOf),
    ))
      'final state: $difference',
  ];

  List<String> checkIgnored() => [
    for (final ignored in _ignored)
      if (!_isJustlyIgnored(ignored))
        'ignored: ${ignored.writer}: the server ignored command '
            '${ignored.command.id} (${ignored.command.kind} '
            '${ignored.command.dataType} ${ignored.command.recordId}) '
            'although it should have won',
  ];

  RecordKey _keyOf(SyncRequestCommand command) =>
      (dataType: command.dataType, recordId: command.recordId);

  ChangedRecord _recordOf(SyncRequestCommand command) => _records.putIfAbsent(
    _keyOf(command),
    () => ChangedRecord(command.scopeId),
  );

  Set<RecordKey> get _createdRecords => {
    for (final MapEntry(:key, value: record) in _records.entries)
      if (record.creation != null) key,
  };

  /// Where equal times or overlapping requests leave the order open, the result
  /// follows [snapshot].
  DeviceSnapshot _expect(
    DeviceSnapshot snapshot, {
    required DeviceSnapshot scopes,
    required String? Function(String userName, {required String listId})
    memberIdOf,
  }) {
    final expected = {
      for (final MapEntry(key: table, value: rows) in scopes.entries)
        table: {...rows},
    };
    for (final MapEntry(:key, value: record) in _records.entries) {
      if (!record.exists ||
          !scopes[$SyncScopesTable.$name]!.containsKey(record.scopeId)) {
        continue;
      }
      final table = tableOf(key.dataType);
      expected[table]![key.recordId] = record.expectRow(
        key,
        actual: snapshot[table]![key.recordId] ?? const {},
        memberIdOf: (userName) => memberIdOf(userName, listId: record.scopeId),
      );
    }
    return expected;
  }

  bool _isJustlyIgnored(_IgnoredCommand ignored) {
    final (:command, :span, :targetExisted, writer: _) = ignored;
    final record = _records[_keyOf(command)];
    if (record?.creation == null) {
      return command.kind != 'create';
    }
    if (command.kind != 'create' &&
        !targetExisted &&
        !record!.existedBefore(span)) {
      return true;
    }
    return record!.isDeleted ||
        command.kind != 'delete' && record.outdates(command);
  }
}
