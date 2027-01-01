import 'dart:collection';
import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../recording/membership/membership_operation.dart';
import '../../recording/order/event_span.dart';
import '../../recording/sync_book.dart';
import '../device_observation.dart';
import '../expected_rows.dart';
import '../history/membership_history.dart';
import '../history/sharing_overlap.dart';
import '../membership/expected_membership.dart';
import '../membership/sharing_attempt.dart';
import '../membership/sharing_effect.dart';
import '../membership/sharing_outcome_rule.dart';
import '../membership/sharing_request_rule.dart';
import '../membership/waiting_command_rule.dart';
import '../rules/decision_rules.dart';
import '../rules/former_account_rule.dart';
import '../rules/identity_rule.dart';
import '../rules/notice_rule.dart';
import '../rules/problem_rule.dart';
import '../rules/result_rule.dart';
import 'applied_changes.dart';
import 'server_mirror.dart';
import 'version_rule.dart';

typedef _Attempt = ({
  SharingAttempt attempt,
  EventSpan span,
  bool isListShown,
  int serverTime,
});

/// The account status a device has to show after an answer, null without one.
typedef _ReceivedStatus = ({
  SyncExchange exchange,
  String scopeId,
  Map<String, Object?>? row,
});

/// Compares the devices of a run, which act at the same time, with what the
/// rules of the sync demand. Requests that overlapped have no known order, so
/// nothing here depends on it. Only the operations on shared lists follow one
/// another.
class ConcurrentChecks {
  /// Calls [onRejection] once for every decision of the server to reject, and
  /// the other two once for every occurrence.
  ConcurrentChecks(
    this._book, {
    required void Function(SyncRejectionReason reason) onRejection,
    required this._onSharingEffect,
    required this._onSharingOverlap,
  }) : _decisionRules = DecisionRules(
         onRejection: onRejection,
         onSharingEffect: _onSharingEffect,
       );

  final SyncBook _book;
  final void Function(SharingEffect effect) _onSharingEffect;
  final void Function(SharingOverlap overlap) _onSharingOverlap;
  final DecisionRules _decisionRules;
  late final _history = MembershipHistory(
    ExpectedMembership(
      referenceTo: (listId, userName, operation) =>
          _appliedChanges.referenceTo(listId, userName, operation),
      onSharingEffect: _onSharingEffect,
    ),
    accountAccess: _book.accountAccess,
    onSharingOverlap: _onSharingOverlap,
  );
  final _waitingCommandRule = WaitingCommandRule();
  final _formerAccountRule = FormerAccountRule();
  final _resultRule = ResultRule();
  final _identityRule = IdentityRule();
  final _noticeRule = NoticeRule();
  final _versionRule = VersionRule();
  var _appliedChanges = AppliedChanges();
  var _changesInSnapshot = AppliedChanges();
  ExpectedMembership? _membershipInSnapshot;
  var _judgedExchangeCount = 0;
  var _judgedOperationCount = 0;
  final _attempts = <_Attempt>[];

  /// Until the changes of the rights that overlap their answers are recorded.
  final _receivedStatuses = <_ReceivedStatus>[];
  final _followedExchangeCounts = <String, int>{};
  final _mirrors = <String, ServerMirror>{};

  final _knownScopeIds = <String, List<({int tick, Set<String> scopeIds})>>{};

  /// Has to run while no device acts.
  void noteClockChange(String deviceName) {
    // Judged later, an answer from before would count as a correction.
    final failures = _judgeNewExchanges();
    _decisionRules.noteClockChange(deviceName);
    _failWith(failures);
  }

  /// Has to run right after the cleanup that follows the jump, while no device
  /// acts and no exchange is open.
  void noteClockJump() {
    final failures = _judgeNewExchanges();
    _history.noteClockJump();
    _resultRule.noteClockJump();
    _decisionRules.noteClockJump();
    _failWith(failures);
  }

  /// Has to run right after the server took the snapshot, while no device acts
  /// and no exchange is open.
  void noteServerSnapshot() {
    final failures = _judgeNewExchanges();
    _changesInSnapshot = AppliedChanges.copyOf(_appliedChanges);
    _membershipInSnapshot = _history.takeSnapshot();
    _resultRule.noteServerSnapshot();
    _decisionRules.noteServerSnapshot();
    _failWith(failures);
  }

  /// Has to run right after the server went back to the snapshot, while no
  /// device acts and no exchange is open.
  void noteServerRestore() {
    final failures = [
      ..._judgeNewExchanges(),
      // The changes that justify these commands are lost afterwards.
      ..._appliedChanges.checkIgnored(),
    ];
    _appliedChanges = _appliedChanges.restoredTo(_changesInSnapshot);
    _history.restoreTo(_membershipInSnapshot!);
    _resultRule.noteServerRestore();
    _decisionRules.noteServerRestore();
    _identityRule.noteServerRestore();
    _failWith(failures);
  }

  /// Has to see the writes of the server in their order. They may run beside the
  /// steps of the devices.
  void noteServerWrite(RecordedResult result, {required String userName}) {
    _appliedChanges.addServerWrite(result, userName: userName);
    final scopeId = result.command.scopeId;
    _failWith([
      if (!_history.isPersonalScopeOf(userName, scopeId))
        'access: the server wrote for $userName into the scope $scopeId',
    ]);
  }

  /// Has to run after every step of a device, so that no sign-out and no queued
  /// command is missed.
  void noteStep(
    String deviceName, {
    required bool isSignedIn,
    required Iterable<String> queuedCommandIds,
  }) {
    final wasClockUncorrected = _decisionRules.isClockUncorrected(deviceName);
    final failures = _followDevice(deviceName, isSignedIn: isSignedIn);
    _decisionRules.noteQueue(
      queuedCommandIds,
      isClockUncorrected: wasClockUncorrected,
    );
    _failWith(failures);
  }

  /// Has to run right after the attempt, whose first request came after [begin].
  void noteAttempt(
    SharingAttempt attempt, {
    required int begin,
    required DeviceObservation device,
    required DateTime serverTime,
  }) => _attempts.add((
    attempt: attempt,
    span: EventSpan(begin, _book.takeTick()),
    isListShown: device.snapshot[$ShoppingListsTable.$name]!.containsKey(
      attempt.listId,
    ),
    serverTime: serverTime.millisecondsSinceEpoch,
  ));

  /// Expects devices at rest and no open exchange.
  void checkBatch(List<DeviceObservation> devices) =>
      _failWith([..._judgeNewExchanges(), ...devices.expand(_checkDevice)]);

  /// Has to run after the account of the user was deleted and [noteStep] saw all
  /// devices of the user signed out, while no exchange is open.
  void endAccount(String userName) {
    final failures = [
      ..._judgeNewExchanges(),
      // The changes that justify these commands are dropped afterwards.
      ..._appliedChanges.checkIgnored(),
    ];
    final (:endedScopeIds, :formerName) = _history.endAccount(userName);
    _appliedChanges.endAccount(
      userName,
      endedScopeIds: endedScopeIds,
      formerName: formerName,
    );
    _decisionRules.noteEndedLists(endedScopeIds);
    _formerAccountRule.noteAccountEnd(
      userName,
      keptMemberIds: _history.memberIdsByList,
    );
    _book.accountAccess.endAccount(userName);
    _failWith(failures);
  }

  /// Expects devices whose last exchange came after every change.
  void checkEnd(List<DeviceObservation> devices) => _failWith([
    ..._judgeNewExchanges(),
    for (final device in devices) ...[
      ..._checkDevice(device),
      ...checkEmptyQueue(device),
      ..._appliedChanges.checkState(
        device.name,
        device.snapshot,
        scopes: _history.snapshotWithoutRecords(device.userName),
        memberIdOf: _history.memberIdOf,
      ),
    ],
    ..._checkSharedRecords(devices),
    ..._appliedChanges.checkIgnored(),
  ]);

  /// Every user sees the same lists and items, also where the order of the
  /// requests leaves more than one result open.
  List<String> _checkSharedRecords(List<DeviceObservation> devices) {
    final failures = <String>[];
    for (final table in [
      $ShoppingListsTable.$name,
      $ShoppingListItemsTable.$name,
    ]) {
      final first = <String, (String deviceName, String row)>{};
      for (final device in devices) {
        for (final MapEntry(key: recordId, value: row)
            in device.snapshot[table]!.entries) {
          final (deviceName, expected) = first.putIfAbsent(
            recordId,
            () => (device.name, jsonEncode(row)),
          );
          if (jsonEncode(row) != expected) {
            failures.add(
              'final state: $table $recordId differs between $deviceName '
              '($expected) and ${device.name} (${jsonEncode(row)})',
            );
          }
        }
      }
    }
    return failures;
  }

  List<String> _judgeNewExchanges() {
    final exchanges = _book.exchanges.skip(_judgedExchangeCount).toList()
      ..sort((first, second) => first.span.end.compareTo(second.span.end));
    final operations = _book.membershipOperations
        .skip(_judgedOperationCount)
        .toList();
    final answered = [
      for (final exchange in exchanges)
        if (exchange.response case final response?) (exchange, response),
    ];
    _judgedExchangeCount = _book.exchanges.length;
    _judgedOperationCount = _book.membershipOperations.length;
    // First, because the history cannot explain such an exchange.
    _failWith(exchanges.expand(_formerAccountRule.check).toList());
    final failures = [
      for (final deviceName in {
        for (final exchange in exchanges) exchange.deviceName,
      })
        ..._readAnswers(deviceName),
    ];
    for (final (exchange, response) in answered) {
      _decisionRules.noteLists(response);
      _appliedChanges.add(exchange, response);
    }
    for (final (exchange, response) in answered) {
      _appliedChanges.addFirstLists(exchange, response);
    }
    failures.addAll(_history.addScopes(answered));
    // An answer can show whatever began before its end, and an operation can
    // name what the answers before its begin brought.
    final waiting = Queue.of(operations);
    for (final (exchange, response) in answered) {
      while (waiting.isNotEmpty &&
          waiting.first.span.begin < exchange.span.end) {
        failures.addAll(_judgeOperation(waiting.removeFirst(), exchanges));
      }
      failures.addAll(_judgeAnswer(exchange, response));
    }
    for (final operation in waiting) {
      failures.addAll(_judgeOperation(operation, exchanges));
    }
    failures
      ..addAll(_attempts.expand(_judgeAttempt))
      ..addAll(_receivedStatuses.expand(_judgeStatus))
      ..addAll(_history.settle());
    _attempts.clear();
    _receivedStatuses.clear();
    for (final known in _knownScopeIds.values) {
      known.removeRange(0, known.length - 1);
    }
    _decisionRules.forgetRecreatedLists();
    _appliedChanges.forgetRecreatedRecords();
    return failures;
  }

  List<String> _judgeAnswer(SyncExchange exchange, RecordedResponse response) {
    final (:access, :problems) = _history.explain(
      exchange,
      response,
      knownScopeIds:
          _knownScopeIds[exchange.deviceName]
              ?.where((known) => known.tick < exchange.span.begin)
              .lastOrNull
              ?.scopeIds ??
          const {},
    );
    return [
      ...problems,
      ..._resultRule.check(exchange, response),
      ..._decisionRules.judge(
        exchange,
        response,
        access: access,
        accountAccesses: _book.accountAccess.possibleDuring(
          exchange.userName,
          exchange.span,
        ),
      ),
      ..._identityRule.check(exchange, response),
    ];
  }

  List<String> _judgeOperation(
    MembershipOperation operation,
    List<SyncExchange> exchanges,
  ) {
    final overlapping = exchanges.where(
      (exchange) =>
          exchange.deviceName != operation.deviceName &&
          exchange.span.overlaps(operation.span),
    );
    if (overlapping.isNotEmpty) {
      _onSharingOverlap(SharingOverlap.operationBesideExchange);
    }
    if (overlapping
        .expand((exchange) => exchange.response?.results ?? <RecordedResult>[])
        .any(
          (result) =>
              result.isAppliedListDeletion &&
              !result.isRepetition &&
              result.command.scopeId == operation.scopeId,
        )) {
      _onSharingOverlap(SharingOverlap.listDeletionBesideOperation);
    }
    _history.apply(operation);
    return _waitingCommandRule.check(operation);
  }

  /// One of the states the device can have found has to justify everything.
  List<String> _judgeAttempt(_Attempt noted) {
    final (:attempt, :span, :isListShown, :serverTime) = noted;
    final failuresByView = [
      for (final view in _history.viewsAfter(
        span,
        userName: attempt.userName,
        listId: attempt.listId,
        joinInvitationId: attempt.joinInvitationId,
        serverTime: serverTime,
      ))
        checkSharingOutcome(
          attempt,
          view: view,
          isListShown: isListShown,
          exchanges: _book.exchanges,
        ),
    ];
    return [
      ...checkSharingRequests(attempt),
      if (failuresByView.every((failures) => failures.isNotEmpty))
        ...failuresByView.first,
    ];
  }

  /// The status can be newer than the right behind the results of the same
  /// answer, so it only has to fit one of the possible rights.
  List<String> _judgeStatus(_ReceivedStatus received) {
    final (:exchange, :scopeId, :row) = received;
    final possible = [
      for (final access in _book.accountAccess.possibleDuring(
        exchange.userName,
        exchange.span,
      ))
        jsonEncode(accountStatusRowOf(access, scopeId: scopeId)),
    ];
    return [
      if (row == null)
        'account status: after the answer to ${exchange.deviceName} it is '
            'missing'
      else if (!possible.contains(jsonEncode(row)))
        'account status: after the answer to ${exchange.deviceName} it is '
            '${jsonEncode(row)} instead of ${possible.join(' or ')}',
    ];
  }

  List<String> _checkDevice(DeviceObservation device) => [
    ..._followDevice(device.name, isSignedIn: device.isSignedIn),
    ...checkShownState(device, basis: _mirrors[device.name]!.snapshot),
    ..._noticeRule.check(device),
    ...checkProblems(device),
  ];

  List<String> _followDevice(String deviceName, {required bool isSignedIn}) {
    final failures = _readAnswers(deviceName);
    if (!isSignedIn) {
      _mirrors[deviceName]!.clear();
      _noticeRule.forget(deviceName);
      _noteKnownScopes(deviceName, tick: _book.takeTick());
    }
    return failures;
  }

  List<String> _readAnswers(String deviceName) {
    final failures = <String>[];
    final mirror = _mirrors.putIfAbsent(deviceName, ServerMirror.new);
    for (final exchange in _book.exchanges.skip(
      _followedExchangeCounts[deviceName] ?? 0,
    )) {
      final response = exchange.response;
      if (exchange.deviceName != deviceName ||
          response == null ||
          !exchange.isReceived) {
        continue;
      }
      _decisionRules.noteReceivedAnswer(deviceName);
      _noticeRule.demand(exchange, response);
      mirror.apply(response);
      for (final MapEntry(key: scopeId, value: scope)
          in mirror.snapshot[$SyncScopesTable.$name]!.entries) {
        if (scope['kind'] == personalKind) {
          _receivedStatuses.add((
            exchange: exchange,
            scopeId: scopeId,
            row: mirror.snapshot[$AccountStatusesTable.$name]![scopeId],
          ));
        }
      }
      _noteKnownScopes(deviceName, tick: exchange.span.end);
      failures.addAll(_versionRule.check(deviceName, response.tokenState));
    }
    _followedExchangeCounts[deviceName] = _book.exchanges.length;
    return failures;
  }

  void _noteKnownScopes(String deviceName, {required int tick}) =>
      _knownScopeIds.putIfAbsent(deviceName, () => []).add((
        tick: tick,
        scopeIds: {
          ..._mirrors[deviceName]!.snapshot[$SyncScopesTable.$name]!.keys,
        },
      ));

  void _failWith(List<String> failures) {
    if (failures.isNotEmpty) {
      fail(failures.join('\n'));
    }
  }
}
