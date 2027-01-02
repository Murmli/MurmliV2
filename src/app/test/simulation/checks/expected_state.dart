import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../device/device_snapshot.dart';
import '../recording/account_access/account_access_history.dart';
import '../recording/membership/membership_operation.dart';
import '../recording/order/event_span.dart';
import '../recording/sync_book.dart';
import 'expected_rows.dart';
import 'membership/expected_membership.dart';
import 'membership/sharing_effect.dart';

/// The rights behind one answer: those to the scope of each result, right
/// before the server decided, and how the user lost each removed scope.
typedef AnswerAccess = ({
  List<ScopeAccess> beforeResults,
  Map<String, ScopeLoss> losses,
});

/// The state of the server that the rules of the sync demand after the applied
/// exchanges and sharing operations of all users. It uses no rule code of the
/// app, whose errors it would share.
class ExpectedState {
  /// Without [accountAccess] every account may do everything.
  ExpectedState({this._onSharingEffect, AccountAccessHistory? accountAccess})
    : _accountAccess = accountAccess ?? AccountAccessHistory();

  factory ExpectedState.copyOf(ExpectedState other) =>
      ExpectedState(
          onSharingEffect: other._onSharingEffect,
          accountAccess: other._accountAccess,
        )
        .._membership.addCopyOf(other._membership)
        .._scopes.addAll({
          for (final MapEntry(key: scopeId, value: scope)
              in other._scopes.entries)
            scopeId: scope.copy(),
        })
        .._deletedRecords.addAll(other._deletedRecords)
        .._processedCommandIds.addAll(other._processedCommandIds)
        .._usersWithFirstList.addAll(other._usersWithFirstList);

  final void Function(SharingEffect effect)? _onSharingEffect;
  final AccountAccessHistory _accountAccess;
  final _scopes = <String, _ExpectedScope>{};
  late final _membership = ExpectedMembership(
    referenceTo: (scopeId, userName, _) =>
        _scopes[scopeId]!.records.entries.any(
          // The list itself names nobody.
          (entry) =>
              entry.key.dataType == shoppingListItem &&
              (entry.value.createdBy == userName ||
                  entry.value.changedBy == userName),
        )
        ? EntryReference.certain
        : EntryReference.none,
    onSharingEffect: (effect) => _onSharingEffect?.call(effect),
  );

  final _deletedRecords = <RecordKey>{};
  final _processedCommandIds = <String>{};
  final _usersWithFirstList = <String>{};

  /// Has to see every exchange of all devices in their order, and between them
  /// [applyOperation] every operation. Returns null without an answer.
  AnswerAccess? apply(SyncExchange exchange) {
    final response = exchange.response;
    if (response == null) {
      return null;
    }
    final SyncExchange(:deviceName, :userName) = exchange;
    final beforeResults = <ScopeAccess>[];
    for (final result in response.results) {
      beforeResults.add(accessOf(userName, result.command.scopeId));
      _applyResult(result, writer: deviceName, userName: userName);
    }
    final losses = {
      for (final scope in response.removedScopes)
        scope.scopeId: ?_membership.lossOf(userName, scope.scopeId),
    };
    for (final SyncRemovedScope(:scopeId) in response.removedScopes) {
      if (!losses.containsKey(scopeId)) {
        _failIfForeign(scopeId, reader: deviceName, userName: userName);
      }
    }
    for (final block in response.scopes) {
      _failIfForeign(block.scopeId, reader: deviceName, userName: userName);
      _readBlock(
        block,
        deviceName: deviceName,
        userName: userName,
        serverTime: response.serverTime,
        span: exchange.span,
      );
    }
    return (beforeResults: beforeResults, losses: losses);
  }

  /// Has to see every operation right after the exchanges that precede it.
  void applyOperation(MembershipOperation operation) {
    _membership.apply(
      operation,
      accountAccess: _accountAccess
          .possibleDuring(operation.userName, operation.span)
          .single,
    );
    if (operation case MembershipOperation(
      kind: MembershipOperationKind.changeDisplayName,
      :final userName,
      :final displayName?,
    )) {
      for (final MapEntry(key: scopeId, value: scope) in _scopes.entries) {
        if (scope.personalOf == userName) {
          scope.records[(
            dataType: accountProfile,
            recordId: scopeId,
          )] = _ExpectedRecord.writtenByServer({
            'displayName': displayName,
            'displayNameConfirmed': true,
          });
        }
      }
    }
  }

  ScopeAccess accessOf(String userName, String scopeId) =>
      switch (_scopes[scopeId]?.personalOf) {
        null => _membership.accessOf(userName, scopeId),
        final personalOf when personalOf == userName => ScopeAccess.owner,
        _ => ScopeAccess.none,
      };

  SharingView viewOf(
    String userName, {
    required String? listId,
    required String? joinInvitationId,
    required int serverTime,
  }) => _membership.viewOf(
    userName,
    listId: listId,
    joinInvitationId: joinInvitationId,
    serverTime: serverTime,
  );

  /// Has to see every write of the server right after the exchanges that ended
  /// before it.
  void applyServerWrite(RecordedResult result, {required String userName}) =>
      _applyResult(result, writer: serverWriter, userName: userName);

  /// The state after the server went back to that of the [snapshot].
  ExpectedState restoredTo(ExpectedState snapshot) =>
      ExpectedState.copyOf(snapshot)
        .._membership.noteRestore(discarded: _membership);

  /// Has to run after the cleanup that follows the jump.
  void noteClockJump() => _membership.noteClockJump();

  /// Ends the account of the user, who may get a new one. Its own lists end for
  /// everybody, and what it wrote in the lists of others stays. Returns the
  /// scopes that ended. No restore may follow, because it would bring the
  /// account back.
  Set<String> endAccount(String userName) {
    final endedScopeIds = {
      for (final scopeId in _scopes.keys)
        if (accessOf(userName, scopeId) == ScopeAccess.owner) scopeId,
    };
    final formerName = _membership.endAccount(userName);
    _scopes.removeWhere((scopeId, _) => endedScopeIds.contains(scopeId));
    for (final scope in _scopes.values) {
      for (final record in scope.records.values) {
        record.replaceUser(userName, by: formerName);
      }
    }
    _usersWithFirstList.remove(userName);
    return endedScopeIds;
  }

  Map<String, Set<String>> get memberIdsByList => _membership.memberIdsByScope;

  Set<String> visibleScopeIds(String userName) => {
    for (final scopeId in _scopes.keys)
      if (_hasAccess(userName, scopeId)) scopeId,
  };

  /// With the account status a request [during] that span has to find, or the
  /// current one.
  DeviceSnapshot snapshot(String userName, {EventSpan? during}) {
    final snapshot = emptySnapshot();
    for (final MapEntry(key: scopeId, value: scope) in _scopes.entries) {
      if (!_hasAccess(userName, scopeId)) {
        continue;
      }
      snapshot[$SyncScopesTable.$name]![scopeId] = SyncScope(
        scopeId: scopeId,
        kind: scope.kind,
      ).toJson();
      if (scope.personalOf == null) {
        _membership.addMembersTo(snapshot, scopeId, viewer: userName);
      } else {
        snapshot[tableOf(accountStatus)]![scopeId] = accountStatusRowOf(
          during == null
              ? _accountAccess.latestOf(userName)
              : _accountAccess.possibleDuring(userName, during).single,
          scopeId: scopeId,
        );
      }
      for (final MapEntry(:key, value: record) in scope.records.entries) {
        snapshot[tableOf(key.dataType)]![key.recordId] = rowOf(
          key.dataType,
          scopeId: scopeId,
          recordId: key.recordId,
          fields: record.fields,
          createdAt: record.createdAt,
          changedAt: record.changedAt,
          changedBy: switch (record.changedBy) {
            final changedBy? => _membership.memberIdOf(
              changedBy,
              scopeId: scopeId,
            ),
            null => null,
          },
        );
      }
    }
    return snapshot;
  }

  void _failIfForeign(
    String scopeId, {
    required String reader,
    required String userName,
  }) {
    if (accessOf(userName, scopeId) == ScopeAccess.none) {
      fail(
        '$reader of $userName has access to the scope $scopeId of '
        '${_scopes[scopeId]!.personalOf ?? _membership.ownerNameOf(scopeId)}',
      );
    }
  }

  bool _hasAccess(String userName, String scopeId) =>
      switch (accessOf(userName, scopeId)) {
        ScopeAccess.member || ScopeAccess.owner => true,
        ScopeAccess.none || ScopeAccess.missingScope => false,
      };

  void _applyResult(
    RecordedResult result, {
    required String writer,
    required String userName,
  }) {
    final RecordedResult(:command, :status) = result;
    final isApplied = status == SyncResultStatus.applied;
    if (!isApplied && status != SyncResultStatus.ignored ||
        !_processedCommandIds.add(command.id)) {
      return;
    }
    _failIfForeign(command.scopeId, reader: writer, userName: userName);
    if (isApplied) {
      _applyCommand(command, userName: userName);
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
      return command.isListCreation;
    }
    final record = scope.records[key];
    return switch (command.kind) {
      'create' => record == null || record.isChangedBy(command),
      'setFields' => record != null && record.isChangedBy(command),
      'delete' => record != null,
      _ => throw StateError('Unknown command kind ${command.kind}'),
    };
  }

  void _applyCommand(SyncRequestCommand command, {required String userName}) {
    final key = (dataType: command.dataType, recordId: command.recordId);
    if (_deletedRecords.contains(key)) {
      return;
    }
    if (command.isListCreation && !_scopes.containsKey(command.scopeId)) {
      _addList(command.scopeId, ownerName: userName);
    }
    final records = _scopes[command.scopeId]?.records;
    if (records == null) {
      return;
    }
    switch (command.kind) {
      case 'create':
        if (records[key] case final record?) {
          record.takeOver(command, changedBy: userName);
        } else {
          records[key] = _ExpectedRecord.create(command, createdBy: userName);
        }
      case 'setFields':
        records[key]?.takeOver(command, changedBy: userName);
      case 'delete':
        _deletedRecords.add(key);
        records.remove(key);
        if (command.isListDeletion) {
          _scopes.remove(command.scopeId);
          _membership.removeScope(command.scopeId, deletedBy: userName);
        }
      default:
        throw StateError('Unknown command kind ${command.kind}');
    }
  }

  _ExpectedScope _addList(String scopeId, {required String ownerName}) {
    _membership.addScope(scopeId, ownerName: ownerName);
    return _scopes[scopeId] = _ExpectedScope(kind: shoppingList);
  }

  void _readBlock(
    SyncScopeBlock block, {
    required String deviceName,
    required String userName,
    required int serverTime,
    required EventSpan span,
  }) {
    final scope = _scopes[block.scopeId] ??= _scopeWithoutCommand(
      block,
      deviceName: deviceName,
      userName: userName,
      serverTime: serverTime,
    );
    if (block.kind != scope.kind) {
      fail(
        'The response to $deviceName calls the scope ${block.scopeId} '
        '${block.kind} instead of ${scope.kind}',
      );
    }
    _readProfile(block, scope, userName: userName);
    for (final record in block.records) {
      if (scope.personalOf != null &&
          record.dataType == accountStatus &&
          record.id == block.scopeId) {
        _checkStatus(
          record,
          deviceName: deviceName,
          userName: userName,
          span: span,
        );
      } else if (!scope.records.containsKey((
        dataType: record.dataType,
        recordId: record.id,
      ))) {
        fail(
          'The response to $deviceName names the unknown record '
          '${record.dataType} ${record.id} in the scope ${block.scopeId}',
        );
      }
    }
    if (scope.personalOf == null) {
      _membership.learnOwnName(block, viewer: userName);
      final reading = _membership.readMembers(
        block,
        viewer: userName,
        deviceName: deviceName,
      )..learn();
      if (reading.problems.isNotEmpty) {
        fail(reading.problems.join('\n'));
      }
    }
  }

  /// Only an operation changes the name, so the first answer that names the
  /// profile holds for all later ones.
  void _readProfile(
    SyncScopeBlock block,
    _ExpectedScope scope, {
    required String userName,
  }) {
    if (scope.personalOf == null) {
      return;
    }
    for (final record in block.records) {
      if (record.dataType == accountProfile && record.id == block.scopeId) {
        final fields = record.fields! as Map<String, Object?>;
        scope.records.putIfAbsent((
          dataType: accountProfile,
          recordId: record.id,
        ), () => _ExpectedRecord.writtenByServer(fields));
        _membership.learnDisplayName(
          userName,
          fields['displayName']! as String,
        );
      }
    }
  }

  /// Only the set rights tell the status, so that a wrong answer shows.
  void _checkStatus(
    SyncRecord record, {
    required String deviceName,
    required String userName,
    required EventSpan span,
  }) {
    final differences = describeDifferences(
      firstName: 'the response to $deviceName',
      first: {
        'status': {
          record.id: rowOf(
            accountStatus,
            scopeId: record.id,
            recordId: record.id,
            fields: record.fields! as Map<String, Object?>,
            createdAt: 0,
            changedAt: 0,
            changedBy: null,
          ),
        },
      },
      secondName: 'the set rights',
      second: {
        'status': {
          record.id: accountStatusRowOf(
            _accountAccess.possibleDuring(userName, span).single,
            scopeId: record.id,
          ),
        },
      },
    );
    if (differences.isNotEmpty) {
      fail(
        'The response to $deviceName names another account status of $userName '
        'than the set one:\n${differences.join('\n')}',
      );
    }
  }

  /// The server creates only the personal scope with the profile and the first
  /// list of each account by itself.
  _ExpectedScope _scopeWithoutCommand(
    SyncScopeBlock block, {
    required String deviceName,
    required String userName,
    required int serverTime,
  }) {
    final isPersonal =
        block.kind == personalKind &&
        _scopes.values.every((scope) => scope.personalOf != userName);
    if (isPersonal) {
      return _ExpectedScope(kind: personalKind, personalOf: userName);
    }
    if (!isFirstList(block) || !_usersWithFirstList.add(userName)) {
      fail(
        'The response to $deviceName names the unknown scope '
        '${block.scopeId} (${block.kind})',
      );
    }
    return _addList(block.scopeId, ownerName: userName)
      ..records[(dataType: shoppingList, recordId: block.scopeId)] =
          _ExpectedRecord.firstList(createdAt: serverTime);
  }
}

class _ExpectedScope {
  _ExpectedScope({required this.kind, this.personalOf});

  final String kind;

  /// The only user of a personal scope, null for a list.
  final String? personalOf;

  final records = <RecordKey, _ExpectedRecord>{};

  _ExpectedScope copy() =>
      _ExpectedScope(kind: kind, personalOf: personalOf)
        ..records.addAll({
          for (final MapEntry(:key, value: record) in records.entries)
            key: _ExpectedRecord.copyOf(record),
        });
}

class _ExpectedRecord {
  /// A field no group contains counts only here, like the language of an item.
  _ExpectedRecord.create(SyncRequestCommand command, {required this.createdBy})
    : fields = {
        ...?command.fields,
        'aiPending': command.fields?['freeText'] == true,
      },
      createdAt = command.time,
      changedAt = command.time {
    takeOver(command, changedBy: createdBy!);
  }

  /// The server writes the empty name with its own time, so older renames lose.
  _ExpectedRecord.firstList({required this.createdAt})
    : fields = {'name': ''},
      changedAt = createdAt,
      createdBy = null {
    _groupTimes['name'] = createdAt;
  }

  _ExpectedRecord.writtenByServer(this.fields)
    : createdAt = 0,
      changedAt = 0,
      createdBy = null;

  _ExpectedRecord.copyOf(_ExpectedRecord other)
    : fields = {...other.fields},
      createdAt = other.createdAt,
      changedAt = other.changedAt,
      createdBy = other.createdBy,
      changedBy = other.changedBy {
    _groupTimes.addAll(other._groupTimes);
  }

  final Map<String, Object?> fields;
  final int createdAt;
  int changedAt;

  /// The name of the user, null for a record of the server.
  String? createdBy;

  String? changedBy;

  /// By the first field of the group. A missing group was never written.
  final _groupTimes = <String, int>{};

  void replaceUser(String userName, {required String by}) {
    createdBy = createdBy == userName ? by : createdBy;
    changedBy = changedBy == userName ? by : changedBy;
  }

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

  void takeOver(SyncRequestCommand command, {required String changedBy}) {
    final sent = command.fields ?? const {};
    for (final group in winningGroups(command)) {
      for (final field in group) {
        if (itemContentFields.contains(field) && fields[field] != sent[field]) {
          fields['aiPending'] = false;
        }
        fields[field] = sent[field];
      }
      _groupTimes[group.first] = command.time;
      changedAt = command.time;
      this.changedBy = changedBy;
    }
    fields.addAll(serverFieldsIn(command));
  }
}
