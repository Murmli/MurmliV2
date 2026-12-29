import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../recording/sync_book.dart';
import '../expected_rows.dart';
import '../expected_state.dart';
import '../membership/expected_membership.dart';
import '../membership/sharing_effect.dart';

const _clockAheadTolerance = Duration(minutes: 5);

// The simulation environment keeps its data for one hour only.
const _retention = Duration(hours: 1);

/// Judges whether the server may reject what it rejects and accept what it
/// accepts. Only a command written while the clock of its device was
/// uncorrected may miss the time limits: from a change of that clock until the
/// next answer the device receives. So may a command from before a clock jump.
class DecisionRules {
  DecisionRules({required this._onRejection, this._onSharingEffect});

  final void Function(SyncRejectionReason reason) _onRejection;
  final void Function(SharingEffect effect)? _onSharingEffect;
  final _uncorrectedDevices = <String>{};
  final _seenCommandIds = <String>{};
  final _excusedCommandIds = <String>{};
  var _memory = _ServerMemory();
  var _memoryInSnapshot = _ServerMemory();

  /// The lists created between the snapshot and the restore, also those deleted
  /// again. The token of a device may still name them.
  var _lostListIds = <String>{};

  /// The lists whose create a device parked. No restore changes that.
  final _parkedListIds = <String>{};

  void noteClockChange(String deviceName) =>
      _uncorrectedDevices.add(deviceName);

  /// Has to run once every queue and every earlier answer was seen. The server
  /// then decides anew about all commands except applied deletions of lists.
  void noteClockJump() {
    _excusedCommandIds.addAll(_seenCommandIds);
    _memory.decidedCommandIds.retainAll(_memory.listDeletionIds);
  }

  /// Has to run once every earlier answer was seen.
  void noteServerSnapshot() => _memoryInSnapshot = _memory.copy();

  /// Has to run once every earlier answer was seen.
  void noteServerRestore() {
    final formerListIds = _memory.createdListIds;
    _memory = _memoryInSnapshot.copy();
    _lostListIds = formerListIds.difference(_memory.createdListIds);
  }

  /// Has to run after [judge] saw every answer that the server may have given
  /// before it created one of the lost lists again.
  void forgetRecreatedLists() =>
      _lostListIds = _lostListIds.difference(_memory.createdListIds);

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
  /// first [noteLists] all whose order is unknown. The [access] is null where
  /// no user shares a list and the order of the devices is unknown.
  List<String> judge(
    SyncExchange exchange,
    RecordedResponse response, {
    AnswerAccess? access,
  }) {
    final failures = <String>[];
    if (exchange.parkedCommand case final parked?
        when parked.dataType == shoppingList && parked.kind == 'create') {
      _parkedListIds.add(parked.scopeId);
    }
    final lostListIds = {..._lostListIds};
    for (final (index, result) in response.results.indexed) {
      final RecordedResult(:command, :status, :reason) = result;
      if (!result.isFinal || !_memory.decidedCommandIds.add(command.id)) {
        continue;
      }
      final scopeAccess = access?.beforeResults[index];
      if (_findViolation(
            result,
            response.serverTime,
            lostListIds: lostListIds,
            access: scopeAccess,
          )
          case final violation?) {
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
        if (reason == SyncRejectionReason.noAccess &&
            _isDeletionOfList(command) &&
            scopeAccess == ScopeAccess.member) {
          _onSharingEffect?.call(SharingEffect.formerOwnerDeletionRejected);
        }
      }
      if (result.isAppliedListCreation) {
        lostListIds.remove(command.scopeId);
      }
      _rememberList(result);
    }
    for (final scope in response.removedScopes) {
      final loss = access?.losses[scope.scopeId];
      if (loss != null
          ? loss.isByOwnAccount != scope.removedByOwnAccount
          : access != null && scope.removedByOwnAccount) {
        failures.add(
          'decisions: ${exchange.deviceName}: the scope ${scope.scopeId} was '
          'removed by '
          '${scope.removedByOwnAccount ? 'the own' : 'another'} account, '
          'although ${loss == null
              ? 'the user never lost it'
              : loss.isByOwnAccount
              ? 'the user deleted or left it'
              : 'another user deleted it or ended the membership'}',
        );
      }
      if (loss == null &&
          !scope.removedByOwnAccount &&
          !_memory.rejectedListIds.contains(scope.scopeId) &&
          !_isKeptFromServer(scope.scopeId) &&
          !lostListIds.contains(scope.scopeId)) {
        failures.add(
          'decisions: ${exchange.deviceName}: the scope ${scope.scopeId} was '
          'removed by another account, although its create was never rejected '
          'or parked and no restore lost it',
        );
      }
    }
    if (exchange.isReceived) {
      noteReceivedAnswer(exchange.deviceName);
    }
    return failures;
  }

  String? _findViolation(
    RecordedResult result,
    int serverTime, {
    required Set<String> lostListIds,
    required ScopeAccess? access,
  }) {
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
        _memory.rejectedListIds.contains(command.scopeId) ||
        _memory.deletedListIds.contains(command.scopeId) ||
        _isKeptFromServer(command.scopeId) ||
        lostListIds.contains(command.scopeId);
    final lacksAccess =
        access == ScopeAccess.none ||
        access == ScopeAccess.member && _isDeletionOfList(command);
    if (!isRejected) {
      return lacksAccess ||
              access == ScopeAccess.missingScope && !_isCreationOfList(command)
          ? 'although the user lacked the access'
          : null;
    }
    return reason == SyncRejectionReason.noAccess &&
            (targetsMissingList || lacksAccess)
        ? null
        : 'without a cause';
  }

  bool _isCreationOfList(SyncRequestCommand command) =>
      command.dataType == shoppingList && command.kind == 'create';

  bool _isDeletionOfList(SyncRequestCommand command) =>
      command.dataType == shoppingList && command.kind == 'delete';

  /// The server may have applied the create before, without the device learning
  /// of it.
  bool _isKeptFromServer(String listId) =>
      _parkedListIds.contains(listId) &&
      !_memory.createdListIds.contains(listId);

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
        _memory.createdListIds.add(command.scopeId);
      } else if (status == SyncResultStatus.rejected &&
          // Rejecting the repeated create after a clock jump leaves the list.
          !_memory.createdListIds.contains(command.scopeId)) {
        _memory.rejectedListIds.add(command.scopeId);
      }
    }
    if (result.isAppliedListDeletion) {
      _memory.listDeletionIds.add(command.id);
      _memory.deletedListIds.add(command.scopeId);
    }
  }
}

/// What the decisions of the server depend on and a restore takes back.
class _ServerMemory {
  final decidedCommandIds = <String>{};
  final listDeletionIds = <String>{};
  final createdListIds = <String>{};
  final rejectedListIds = <String>{};
  final deletedListIds = <String>{};

  _ServerMemory copy() => _ServerMemory()
    ..decidedCommandIds.addAll(decidedCommandIds)
    ..listDeletionIds.addAll(listDeletionIds)
    ..createdListIds.addAll(createdListIds)
    ..rejectedListIds.addAll(rejectedListIds)
    ..deletedListIds.addAll(deletedListIds);
}

String _describeTime(int time) =>
    DateTime.fromMillisecondsSinceEpoch(time, isUtc: true).toIso8601String();
