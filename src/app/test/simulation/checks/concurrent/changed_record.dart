import 'dart:convert';
import 'dart:math';

import 'package:app/app/core/sync/protocol/sync_request.dart';

import '../../recording/order/event_span.dart';
import '../expected_rows.dart';
import '../membership/expected_membership.dart';

/// An applied command. A write of the server has no [span], because nothing
/// asks for its order.
typedef AppliedChange = ({
  SyncRequestCommand command,
  String userName,
  EventSpan? span,
});

class ChangedRecord {
  ChangedRecord(this.scopeId);

  final String scopeId;

  /// Those of one exchange in their order.
  final _changes = <AppliedChange>[];
  AppliedChange? _deletion;

  ChangedRecord copy() => ChangedRecord(scopeId)
    .._changes.addAll(_changes)
    .._deletion = _deletion;

  AppliedChange? get creation =>
      _changes.where((change) => change.command.kind == 'create').firstOrNull;

  bool get isDeleted => _deletion != null;

  bool get exists => creation != null && !isDeleted;

  /// Whether the server had created the record in any case when it processed the
  /// request of [span]. A write of the server without one only concerns records
  /// that exist.
  bool existedBefore(EventSpan? span) => switch (creation!.span) {
    final created? when span != null =>
      identical(created, span) || created.endedBefore(span),
    _ => true,
  };

  void add(AppliedChange change) {
    if (change.command.kind == 'delete') {
      _deletion ??= change;
    } else {
      _changes.add(change);
    }
  }

  void replaceUser(String userName, {required String by}) {
    AppliedChange renamed(AppliedChange change) => change.userName == userName
        ? (command: change.command, userName: by, span: change.span)
        : change;
    _changes.setAll(0, _changes.map(renamed).toList());
  }

  bool outdates(SyncRequestCommand command) =>
      serverFieldsIn(command).isEmpty &&
      _groupsIn(command).every(
        (group) =>
            _changesOf(group).any((change) => change.time > command.time),
      );

  /// The users whose change the server can have processed last.
  Set<String> get _possibleLastUsers => {
    for (final change in _changes)
      if (!_changes.any((other) => _cameBefore(change, other))) change.userName,
  };

  /// Whether the record names the user as its creator or as who changed it last
  /// when the server processes the request of [span], without one while no
  /// request is open.
  EntryReference referenceTo(String userName, {required EventSpan? span}) {
    bool canPrecede(AppliedChange change) =>
        span == null || !span.endedBefore(change.span!);
    bool mustPrecede(AppliedChange change) =>
        span == null || change.span!.endedBefore(span);

    final creation = this.creation;
    final deletion = _deletion;
    if (creation == null ||
        !canPrecede(creation) ||
        deletion != null && mustPrecede(deletion)) {
      return EntryReference.none;
    }
    final isCreator = creation.userName == userName;
    final others = _changes.where(
      (change) => change.userName != userName && canPrecede(change),
    );
    final own = _changes.where(
      (change) => change.userName == userName && canPrecede(change),
    );
    final canBeLast = own.any(
      (change) => !others.any(
        (other) => mustPrecede(other) && _cameBefore(change, other),
      ),
    );
    if (!isCreator && !canBeLast) {
      return EntryReference.none;
    }
    final mustBeLast = own.any(
      (change) =>
          mustPrecede(change) &&
          others.every((other) => _cameBefore(other, change)),
    );
    return (deletion == null || !canPrecede(deletion)) &&
            (isCreator && mustPrecede(creation) || mustBeLast)
        ? EntryReference.certain
        : EntryReference.possible;
  }

  /// Provably, whatever the order of the requests that overlapped.
  bool _cameBefore(AppliedChange first, AppliedChange second) =>
      identical(first.span, second.span)
      ? _changes.indexOf(first) < _changes.indexOf(second)
      : first.span!.endedBefore(second.span!);

  Map<String, Object?> expectRow(
    RecordKey key, {
    required Map<String, Object?> actual,
    required String? Function(String userName) memberIdOf,
  }) {
    final commands = [for (final change in _changes) change.command];
    final times = {for (final command in commands) command.time};
    final changedAt = actual['changedAt'];
    // Only an item has the field.
    final memberIds = key.dataType == shoppingListItem
        ? _possibleLastUsers.map(memberIdOf)
        : const <String?>[];
    Map<String, Object?> rowWith(Map<String, Object?> fields) => rowOf(
      key.dataType,
      scopeId: scopeId,
      recordId: key.recordId,
      fields: fields,
      createdAt: creation!.command.time,
      // That of the change the server processed last.
      changedAt: times.contains(changedAt)
          ? changedAt! as int
          : times.reduce(max),
      changedBy: memberIds.contains(actual['changedBy'])
          ? actual['changedBy'] as String?
          : memberIds.lastOrNull,
    );

    final fields = {...?creation!.command.fields, 'aiPending': _isAiPending};
    for (final group in fieldGroupsOf(key.dataType)) {
      final newest = [
        for (final command in _newestChangesOf(group))
          {for (final field in group) field: command.fields![field]},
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
    commands.map(serverFieldsIn).forEach(fields.addAll);
    return rowWith(fields);
  }

  /// The app only sends a changed value, so the first other value the server
  /// applied ended the wait, whatever the order of the changes.
  bool get _isAiPending {
    final created = creation!.command.fields!;
    return created['freeText'] == true &&
        _changes.every(
          (change) => (change.command.fields ?? const {}).entries.every(
            (sent) =>
                !itemContentFields.contains(sent.key) ||
                sent.value == created[sent.key],
          ),
        );
  }

  Iterable<List<String>> _groupsIn(SyncRequestCommand command) => fieldGroupsOf(
    command.dataType,
  ).where((group) => group.any((command.fields ?? const {}).containsKey));

  Iterable<SyncRequestCommand> _changesOf(List<String> group) => [
    for (final AppliedChange(:command) in _changes)
      if (group.any((command.fields ?? const {}).containsKey)) command,
  ];

  Iterable<SyncRequestCommand> _newestChangesOf(List<String> group) {
    final changes = _changesOf(group);
    if (changes.isEmpty) {
      return const [];
    }
    final newestTime = changes.map((change) => change.time).reduce(max);
    return changes.where((change) => change.time == newestTime);
  }
}
