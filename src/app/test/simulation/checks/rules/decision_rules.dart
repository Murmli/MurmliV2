import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../recording/sync_book.dart';
import '../expected_rows.dart';

const _clockAheadTolerance = Duration(minutes: 5);

// The simulation environment keeps its data for one hour only.
const _retention = Duration(hours: 1);

/// Judges whether the server may reject what it rejects and accept what it
/// accepts. Only a command written while the clock of its device was
/// uncorrected may miss the time limits: from a change of that clock until the
/// next answer the device receives. So may a command from before a clock jump.
class DecisionRules {
  DecisionRules({required this._onRejection});

  final void Function(SyncRejectionReason reason) _onRejection;
  final _uncorrectedDevices = <String>{};
  final _seenCommandIds = <String>{};
  final _excusedCommandIds = <String>{};
  final _decidedCommandIds = <String>{};
  final _listDeletionIds = <String>{};
  final _createdListIds = <String>{};
  final _rejectedListIds = <String>{};
  final _deletedListIds = <String>{};

  void noteClockChange(String deviceName) =>
      _uncorrectedDevices.add(deviceName);

  /// Has to run once every queue and every earlier answer was seen. The server
  /// then decides anew about all commands except applied deletions of lists.
  void noteClockJump() {
    _excusedCommandIds.addAll(_seenCommandIds);
    _decidedCommandIds.retainAll(_listDeletionIds);
  }

  bool isClockUncorrected(String deviceName) =>
      _uncorrectedDevices.contains(deviceName);

  /// Has to see the queue after every step, with the state the clock had
  /// before the action of that step.
  void noteQueue(
    Iterable<String> commandIds, {
    required bool isClockUncorrected,
  }) {
    for (final commandId in commandIds) {
      if (_seenCommandIds.add(commandId) && isClockUncorrected) {
        _excusedCommandIds.add(commandId);
      }
    }
  }

  /// Has to run for an answer [judge] sees only after a further step of the
  /// device.
  void noteReceivedAnswer(String deviceName) =>
      _uncorrectedDevices.remove(deviceName);

  /// Lets the lists that [response] deletes or rejects justify every answer
  /// judged from now on, also those the server gave before.
  void noteLists(RecordedResponse response) =>
      response.results.forEach(_rememberList);

  /// Has to see every answered exchange of all devices in their order, or
  /// first [noteLists] all whose order is unknown.
  List<String> judge(SyncExchange exchange, RecordedResponse response) {
    final failures = <String>[];
    for (final result in response.results) {
      final RecordedResult(:command, :status, :reason) = result;
      if (!result.isFinal || !_decidedCommandIds.add(command.id)) {
        continue;
      }
      if (_findViolation(result, response.serverTime) case final violation?) {
        failures.add(
          'decisions: ${exchange.deviceName}: command ${command.id} '
          '(${command.kind} ${command.dataType} ${command.recordId}) was '
          '${[status.name, ?reason?.name].join(' ')} $violation, command time '
          '${_describeTime(command.time)}, server time '
          '${_describeTime(response.serverTime)}',
        );
      }
      if (status == SyncResultStatus.rejected && reason != null) {
        _onRejection(reason);
      }
      _rememberList(result);
    }
    for (final scope in response.removedScopes) {
      if (!scope.removedByOwnAccount &&
          !_rejectedListIds.contains(scope.scopeId)) {
        failures.add(
          'decisions: ${exchange.deviceName}: the scope ${scope.scopeId} was '
          'removed by another account, although its create was never rejected',
        );
      }
    }
    if (exchange.isReceived) {
      noteReceivedAnswer(exchange.deviceName);
    }
    return failures;
  }

  String? _findViolation(RecordedResult result, int serverTime) {
    final RecordedResult(:command, :reason) = result;
    final isRejected = result.status == SyncResultStatus.rejected;
    final demandedReason = _reasonOfTime(command.time, serverTime);
    if (demandedReason != null) {
      if (!isRejected || reason != demandedReason) {
        return 'although its time demands ${demandedReason.name}';
      }
      return _excusedCommandIds.contains(command.id)
          ? null
          : 'although the clock of its device was corrected';
    }
    final targetsMissingList =
        _rejectedListIds.contains(command.scopeId) ||
        _deletedListIds.contains(command.scopeId);
    return !isRejected ||
            reason == SyncRejectionReason.noAccess && targetsMissingList
        ? null
        : 'without a cause';
  }

  SyncRejectionReason? _reasonOfTime(int time, int serverTime) =>
      time > serverTime + _clockAheadTolerance.inMilliseconds
      ? SyncRejectionReason.clockAhead
      : time < serverTime - _retention.inMilliseconds
      ? SyncRejectionReason.tooOld
      : null;

  void _rememberList(RecordedResult result) {
    final RecordedResult(:command, :status) = result;
    if (command.dataType != shoppingList) {
      return;
    }
    if (command.kind == 'create') {
      if (status == SyncResultStatus.applied) {
        _createdListIds.add(command.scopeId);
      } else if (status == SyncResultStatus.rejected &&
          // Rejecting the repeated create after a clock jump leaves the list.
          !_createdListIds.contains(command.scopeId)) {
        _rejectedListIds.add(command.scopeId);
      }
    }
    if (result.isAppliedListDeletion) {
      _listDeletionIds.add(command.id);
      _deletedListIds.add(command.scopeId);
    }
  }
}

String _describeTime(int time) =>
    DateTime.fromMillisecondsSinceEpoch(time, isUtc: true).toIso8601String();
