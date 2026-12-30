import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../device/device_snapshot.dart';
import '../recording/sync_book.dart';
import 'device_observation.dart';
import 'expected_state.dart';
import 'rules/decision_rules.dart';
import 'rules/former_account_rule.dart';
import 'rules/full_state_rule.dart';
import 'rules/identity_rule.dart';
import 'rules/notice_rule.dart';
import 'rules/problem_rule.dart';
import 'rules/result_rule.dart';

/// Compares the devices of a run, which act one after the other, with what the
/// rules of the sync demand.
class RunChecks {
  /// Calls [onRejection] once for every decision of the server to reject.
  RunChecks(
    this._book, {
    required void Function(SyncRejectionReason reason) onRejection,
  }) : _decisionRules = DecisionRules(onRejection: onRejection);

  final SyncBook _book;
  final DecisionRules _decisionRules;
  final _formerAccountRule = FormerAccountRule();
  final _resultRule = ResultRule();
  final _fullStateRule = FullStateRule();
  final _identityRule = IdentityRule();
  final _noticeRule = NoticeRule();
  var _expectedState = ExpectedState();
  var _stateInSnapshot = ExpectedState();
  var _readExchangeCount = 0;

  /// The expected state after the last response each device received.
  final _bases = <String, DeviceSnapshot>{};

  /// Has to run before the action that follows the change.
  void noteClockChange(String deviceName) =>
      _decisionRules.noteClockChange(deviceName);

  /// Has to run right after the cleanup that follows the jump, while no device
  /// acts.
  void noteClockJump() {
    final failures = _readNewExchanges();
    _resultRule.noteClockJump();
    _decisionRules.noteClockJump();
    _fullStateRule.noteClockJump();
    _failWith(failures);
  }

  /// Has to run right after the server took the snapshot, while no device acts.
  void noteServerSnapshot() {
    final failures = _readNewExchanges();
    _stateInSnapshot = ExpectedState.copyOf(_expectedState);
    _resultRule.noteServerSnapshot();
    _decisionRules.noteServerSnapshot();
    _failWith(failures);
  }

  /// Has to run right after the server went back to the snapshot, while no
  /// device acts. Every device keeps the state of its last answer.
  void noteServerRestore() {
    final failures = _readNewExchanges();
    _expectedState = ExpectedState.copyOf(_stateInSnapshot);
    _resultRule.noteServerRestore();
    _decisionRules.noteServerRestore();
    _identityRule.noteServerRestore();
    _failWith(failures);
  }

  /// Has to run right after the write, while no device acts.
  void noteServerWrite(RecordedResult result, {required String userName}) {
    final failures = _readNewExchanges();
    _expectedState.applyServerWrite(result, userName: userName);
    _fullStateRule.noteResult(result);
    _failWith(failures);
  }

  /// Has to run after every step of [device], so that no sign-out is missed.
  void checkStep(DeviceObservation device) {
    final wasClockUncorrected = _decisionRules.isClockUncorrected(device.name);
    final failures = [..._readNewExchanges(), ..._checkDevice(device)];
    _decisionRules.noteQueue([
      for (final command in device.queue) command.id,
    ], isClockUncorrected: wasClockUncorrected);
    _failWith(failures);
  }

  /// Has to run after the account of the user was deleted and [checkStep] saw
  /// all devices of the user signed out.
  void endAccount(String userName) {
    final failures = _readNewExchanges();
    _formerAccountRule.noteAccountEnd(
      _book.exchanges.where((exchange) => exchange.userName == userName),
    );
    _expectedState.endAccount(userName);
    _failWith(failures);
  }

  /// Expects devices whose last exchange came after every change.
  void checkEnd(List<DeviceObservation> devices) {
    final failures = _readNewExchanges();
    failures.addAll([
      for (final device in devices) ...[
        ..._checkDevice(device),
        for (final difference in describeDifferences(
          firstName: device.name,
          first: device.snapshot,
          secondName: 'the expected state',
          second: _expectedState.snapshot(device.userName),
        ))
          'final state: $difference',
        ...checkEmptyQueue(device),
      ],
    ]);
    _failWith(failures);
  }

  void _failWith(List<String> failures) {
    if (failures.isNotEmpty) {
      fail(failures.join('\n'));
    }
  }

  List<String> _checkDevice(DeviceObservation device) {
    if (!device.isSignedIn) {
      _bases.remove(device.name);
      _noticeRule.forget(device.name);
    }
    return [
      ...checkShownState(device, basis: _bases[device.name]),
      ..._noticeRule.check(device),
      ...checkProblems(device),
    ];
  }

  List<String> _readNewExchanges() {
    final failures = <String>[];
    for (final exchange in _book.exchanges.skip(_readExchangeCount)) {
      // First, because the expected state cannot apply such an exchange.
      _failWith(_formerAccountRule.check(exchange));
      _expectedState.apply(exchange);
      final response = exchange.response;
      if (response == null) {
        continue;
      }
      failures
        ..addAll(_resultRule.check(exchange, response))
        ..addAll(_decisionRules.judge(exchange, response))
        ..addAll(_identityRule.check(exchange, response));
      _decisionRules.forgetRecreatedLists();
      response.results.forEach(_fullStateRule.noteResult);
      if (exchange.isReceived) {
        final snapshot = _expectedState.snapshot(exchange.userName);
        failures.addAll(
          _fullStateRule.check(
            exchange,
            response,
            keptScopeIds: _scopeIdsOf(_bases[exchange.deviceName])
                .where(_scopeIdsOf(snapshot).contains),
          ),
        );
        _bases[exchange.deviceName] = snapshot;
        _noticeRule.demand(exchange, response);
      }
    }
    _readExchangeCount = _book.exchanges.length;
    return failures;
  }
}

Set<String> _scopeIdsOf(DeviceSnapshot? snapshot) => {
  ...?snapshot?[$SyncScopesTable.$name]?.keys,
};
