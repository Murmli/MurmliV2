import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:app/app/core/sync/sync_notice.dart';
import 'package:flutter_test/flutter_test.dart';

import '../device/device_snapshot.dart';
import '../device/simulated_device.dart';
import '../recording/sync_book.dart';
import 'expected_rows.dart';
import 'expected_state.dart';
import 'queued_changes.dart';

/// What a device holds after a step.
typedef DeviceObservation = ({
  String name,
  bool isSignedIn,
  DeviceSnapshot snapshot,
  List<SyncCommand> queue,
  List<SyncNoticeRow> notices,
  List<String> problems,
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
  );
}

/// Compares the devices of a run with what the rules of the sync demand.
class RunChecks {
  RunChecks(this._book);

  final SyncBook _book;
  final _expectedState = ExpectedState();
  var _readExchangeCount = 0;

  /// The expected state after the last response to each device.
  final _bases = <String, DeviceSnapshot>{};
  final _expectedNotices = <String, List<String>>{};

  /// The final result of each command.
  final _decisions = <String, String>{};

  /// Has to run after every step of [device], so that no sign-out is missed.
  void checkStep(DeviceObservation device) {
    final failures = [..._readNewExchanges(), ..._checkDevice(device)];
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
      for (final problem in device.problems)
        'reported problems: ${device.name}: $problem',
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
      _bases[exchange.deviceName] = _expectedState.snapshot();
      failures.addAll(_checkResults(exchange, response));
    }
    _readExchangeCount = _book.exchanges.length;
    return failures;
  }

  /// Also collects the notices the response demands.
  List<String> _checkResults(SyncExchange exchange, RecordedResponse response) {
    final failures = [
      for (final command in exchange.commands.skip(response.results.length))
        'results: ${exchange.deviceName}: command ${command.id} '
            '(${command.kind} ${command.dataType} ${command.recordId}) was '
            'sent without a result',
    ];
    final notices = _expectedNotices.putIfAbsent(exchange.deviceName, () => []);
    final removedScopeIds = <String>{};
    for (final scope in response.removedScopes) {
      removedScopeIds.add(scope.scopeId);
      if (!scope.removedByOwnAccount) {
        notices.add(_describeRemoval(scope.scopeId));
      }
    }
    for (final result in response.results) {
      final RecordedResult(:command, :status, :reason) = result;
      if (!_isFinal(status)) {
        continue;
      }
      final decision = [status.name, ?reason?.name].join(' ');
      final earlier = _decisions[command.id];
      if (earlier != null) {
        if (earlier != decision) {
          failures.add(
            'results: ${exchange.deviceName}: command ${command.id} was '
            '$earlier and is now $decision',
          );
        }
        continue;
      }
      _decisions[command.id] = decision;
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
    return failures;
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

bool _isFinal(SyncResultStatus status) => switch (status) {
  SyncResultStatus.applied ||
  SyncResultStatus.ignored ||
  SyncResultStatus.rejected => true,
  SyncResultStatus.failed ||
  SyncResultStatus.accepted ||
  SyncResultStatus.alreadyProcessed => false,
};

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
