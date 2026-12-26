import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:app/app/core/sync/sync_notice.dart';
import 'package:flutter_test/flutter_test.dart';

import '../device/device_snapshot.dart';
import '../device/simulated_device.dart';
import '../recording/sync_book.dart';
import 'decision_rules.dart';
import 'expected_rows.dart';
import 'expected_state.dart';
import 'queued_changes.dart';

const _unreadableResponseProblem =
    'problem Received an unreadable sync response';

/// What a device holds after a step.
typedef DeviceObservation = ({
  String name,
  bool isSignedIn,
  DeviceSnapshot snapshot,
  List<SyncCommand> queue,
  List<SyncNoticeRow> notices,
  List<String> problems,
  int truncatedAnswerCount,
});

Future<DeviceObservation> observeDevice(SimulatedDevice device) async {
  final database = device.database;
  return (
    name: device.name,
    isSignedIn: device.account != null,
    snapshot: await readDeviceSnapshot(database),
    queue: await database.select(database.syncCommands).get(),
    notices: await database.select(database.syncNotices).get(),
    problems: device.reportedProblems,
    truncatedAnswerCount: device.armedFault.truncatedAnswerCount,
  );
}

/// Compares the devices of a run with what the rules of the sync demand.
class RunChecks {
  /// Calls [onRejection] once for every command the server rejects.
  RunChecks(
    this._book, {
    required void Function(SyncRejectionReason reason) onRejection,
  }) : _decisionRules = DecisionRules(onRejection: onRejection);

  final SyncBook _book;
  final DecisionRules _decisionRules;
  final _expectedState = ExpectedState();
  var _readExchangeCount = 0;

  /// The expected state after the last response each device received.
  final _bases = <String, DeviceSnapshot>{};
  final _expectedNotices = <String, List<String>>{};

  /// The final result of each command.
  final _decisions = <String, String>{};

  /// The commands whose final result reached their device.
  final _receivedResultIds = <String>{};

  /// Has to run before the action that follows the change.
  void noteClockChange(String deviceName) =>
      _decisionRules.noteClockChange(deviceName);

  /// Has to run after every step of [device], so that no sign-out is missed.
  void checkStep(DeviceObservation device) {
    final wasClockUncorrected = _decisionRules.isClockUncorrected(device.name);
    final failures = [..._readNewExchanges(), ..._checkDevice(device)];
    _decisionRules.noteQueue([
      for (final command in device.queue) command.id,
    ], isClockUncorrected: wasClockUncorrected);
    if (failures.isNotEmpty) {
      fail(failures.join('\n'));
    }
  }

  /// Expects devices whose last exchange came after every change.
  void checkEnd(List<DeviceObservation> devices) {
    final failures = _readNewExchanges();
    final expected = _expectedState.snapshot();
    failures.addAll([
      for (final device in devices) ...[
        ..._checkDevice(device),
        for (final difference in describeDifferences(
          firstName: device.name,
          first: device.snapshot,
          secondName: 'the expected state',
          second: expected,
        ))
          'final state: $difference',
        for (final command in device.queue)
          'empty queue: ${device.name} still has command ${command.id} '
              '(${command.kind} ${command.dataType} ${command.recordId})',
      ],
    ]);
    if (failures.isNotEmpty) {
      fail(failures.join('\n'));
    }
  }

  List<String> _checkDevice(DeviceObservation device) {
    if (!device.isSignedIn) {
      _bases.remove(device.name);
      _expectedNotices.remove(device.name);
    }
    return [
      for (final difference in describeDifferences(
        firstName: device.name,
        first: device.snapshot,
        secondName: 'the expected state',
        second: withQueuedChanges(
          _bases[device.name] ?? emptySnapshot(),
          device.queue,
        ),
      ))
        'shown state: $difference',
      ..._checkNotices(device),
      ..._checkProblems(device),
    ];
  }

  List<String> _readNewExchanges() {
    final failures = <String>[];
    for (final exchange in _book.exchanges.skip(_readExchangeCount)) {
      _expectedState.apply(exchange);
      final response = exchange.response;
      if (response == null) {
        continue;
      }
      failures
        ..addAll(_checkResults(exchange, response))
        ..addAll(_decisionRules.judge(exchange, response));
      if (exchange.isReceived) {
        _bases[exchange.deviceName] = _expectedState.snapshot();
        _demandNotices(exchange.deviceName, response);
      }
    }
    _readExchangeCount = _book.exchanges.length;
    return failures;
  }

  List<String> _checkResults(SyncExchange exchange, RecordedResponse response) {
    final failures = [
      for (final command in exchange.commands.skip(response.results.length))
        'results: ${exchange.deviceName}: command ${command.id} '
            '(${command.kind} ${command.dataType} ${command.recordId}) was '
            'sent without a result',
    ];
    for (final result in response.results) {
      if (!result.isFinal) {
        continue;
      }
      final commandId = result.command.id;
      final decision = [result.status.name, ?result.reason?.name].join(' ');
      final earlier = _decisions.putIfAbsent(commandId, () => decision);
      if (earlier != decision) {
        failures.add(
          'results: ${exchange.deviceName}: command $commandId was '
          '$earlier and is now $decision',
        );
      }
    }
    return failures;
  }

  void _demandNotices(String deviceName, RecordedResponse response) {
    final notices = _expectedNotices.putIfAbsent(deviceName, () => []);
    final removedScopeIds = <String>{};
    for (final scope in response.removedScopes) {
      removedScopeIds.add(scope.scopeId);
      if (!scope.removedByOwnAccount) {
        notices.add(_describeRemoval(scope.scopeId));
      }
    }
    for (final result in response.results) {
      final RecordedResult(:command, :status, :reason) = result;
      if (!result.isFinal || !_receivedResultIds.add(command.id)) {
        continue;
      }
      if (status == SyncResultStatus.rejected &&
          !removedScopeIds.contains(command.scopeId)) {
        notices.add(
          _describeRejection(
            scopeId: command.scopeId,
            dataType: command.dataType,
            recordId: command.recordId,
            commandKind: command.kind,
            reason: reason?.name,
          ),
        );
      }
    }
  }

  /// The app reports every truncated answer as unreadable.
  List<String> _checkProblems(DeviceObservation device) {
    final unreadableCount = device.problems
        .where((problem) => problem == _unreadableResponseProblem)
        .length;
    return [
      for (final problem in device.problems)
        if (problem != _unreadableResponseProblem)
          'reported problems: ${device.name}: $problem',
      if (unreadableCount != device.truncatedAnswerCount)
        'reported problems: ${device.name}: $unreadableCount unreadable '
            'responses instead of ${device.truncatedAnswerCount}',
    ];
  }

  List<String> _checkNotices(DeviceObservation device) {
    final missing = [...?_expectedNotices[device.name]];
    final superfluous = [
      for (final notice in device.notices.map(_describeNotice))
        if (!missing.remove(notice)) notice,
    ];
    return [
      for (final notice in missing) 'notices: ${device.name}: missing $notice',
      for (final notice in superfluous)
        'notices: ${device.name}: superfluous $notice',
    ];
  }
}

String _describeNotice(SyncNoticeRow notice) =>
    notice.kind == SyncNoticeKind.removedScope.name
    ? _describeRemoval(notice.scopeId)
    : _describeRejection(
        noticeKind: notice.kind,
        scopeId: notice.scopeId,
        dataType: notice.dataType,
        recordId: notice.recordId,
        commandKind: notice.commandKind,
        reason: notice.reason,
      );

String _describeRemoval(String scopeId) => 'removedScope of the scope $scopeId';

String _describeRejection({
  String noticeKind = 'rejectedCommand',
  required String scopeId,
  required String? dataType,
  required String? recordId,
  required String? commandKind,
  required String? reason,
}) =>
    '$noticeKind of $commandKind $dataType $recordId in the scope $scopeId, '
    'reason $reason';
