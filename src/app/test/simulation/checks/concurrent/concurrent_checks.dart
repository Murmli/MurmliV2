import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../recording/sync_book.dart';
import '../device_observation.dart';
import '../rules/decision_rules.dart';
import '../rules/former_account_rule.dart';
import '../rules/identity_rule.dart';
import '../rules/notice_rule.dart';
import '../rules/problem_rule.dart';
import '../rules/result_rule.dart';
import 'applied_changes.dart';
import 'server_mirror.dart';
import 'version_rule.dart';

/// Compares the devices of a run, which act at the same time, with what the
/// rules of the sync demand. Only the answers one device received have a known
/// order, so nothing here depends on the order in which the server processed
/// the requests of different devices.
class ConcurrentChecks {
  /// Calls [onRejection] once for every decision of the server to reject.
  ConcurrentChecks(
    this._book, {
    required void Function(SyncRejectionReason reason) onRejection,
  }) : _decisionRules = DecisionRules(onRejection: onRejection);

  final SyncBook _book;
  final DecisionRules _decisionRules;
  final _formerAccountRule = FormerAccountRule();
  final _resultRule = ResultRule();
  final _identityRule = IdentityRule();
  final _noticeRule = NoticeRule();
  final _versionRule = VersionRule();
  var _appliedChanges = AppliedChanges();
  var _changesInSnapshot = AppliedChanges();
  var _judgedExchangeCount = 0;
  final _followedExchangeCounts = <String, int>{};
  final _mirrors = <String, ServerMirror>{};

  /// Has to run while no device acts.
  void noteClockChange(String deviceName) =>
      _decisionRules.noteClockChange(deviceName);

  /// Has to run right after the cleanup that follows the jump, while no device
  /// acts and no exchange is open.
  void noteClockJump() {
    final failures = _judgeNewExchanges();
    _resultRule.noteClockJump();
    _decisionRules.noteClockJump();
    _failWith(failures);
  }

  /// Has to run right after the server took the snapshot, while no device acts
  /// and no exchange is open.
  void noteServerSnapshot() {
    final failures = _judgeNewExchanges();
    _changesInSnapshot = AppliedChanges.copyOf(_appliedChanges);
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
    _resultRule.noteServerRestore();
    _decisionRules.noteServerRestore();
    _identityRule.noteServerRestore();
    _failWith(failures);
  }

  /// Has to see the writes of the server in their order. They may run beside the
  /// steps of the devices.
  void noteServerWrite(RecordedResult result, {required String userName}) =>
      _failWith(_appliedChanges.addServerWrite(result, userName: userName));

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
    // No other user shares a list, so nothing of the account stays.
    _formerAccountRule.noteAccountEnd(userName, keptMemberIds: const {});
    _appliedChanges.endAccount(userName);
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
        userName: device.userName,
      ),
    ],
    ..._appliedChanges.checkIgnored(),
  ]);

  List<String> _judgeNewExchanges() {
    final exchanges = _book.exchanges.skip(_judgedExchangeCount).toList();
    final answered = [
      for (final exchange in exchanges)
        if (exchange.response case final response?) (exchange, response),
    ];
    _judgedExchangeCount = _book.exchanges.length;
    final failures = exchanges.expand(_formerAccountRule.check).toList();
    for (final (exchange, response) in answered) {
      _decisionRules.noteLists(response);
      failures.addAll(_appliedChanges.add(exchange, response));
    }
    failures.addAll([
      for (final (exchange, response) in answered) ...[
        ..._resultRule.check(exchange, response),
        ..._decisionRules.judge(exchange, response),
        ..._identityRule.check(exchange, response),
      ],
    ]);
    _decisionRules.forgetRecreatedLists();
    _appliedChanges.forgetRecreatedRecords();
    return failures;
  }

  List<String> _checkDevice(DeviceObservation device) => [
    ..._followDevice(device.name, isSignedIn: device.isSignedIn),
    ...checkShownState(device, basis: _mirrors[device.name]!.snapshot),
    ..._noticeRule.check(device),
    ...checkProblems(device),
  ];

  List<String> _followDevice(String deviceName, {required bool isSignedIn}) {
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
      failures.addAll(_versionRule.check(deviceName, response.tokenState));
    }
    _followedExchangeCounts[deviceName] = _book.exchanges.length;
    if (!isSignedIn) {
      mirror.clear();
      _noticeRule.forget(deviceName);
    }
    return failures;
  }

  void _failWith(List<String> failures) {
    if (failures.isNotEmpty) {
      fail(failures.join('\n'));
    }
  }
}
