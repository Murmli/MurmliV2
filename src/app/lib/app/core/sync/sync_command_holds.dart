import 'package:clock/clock.dart';

typedef SyncHeldRecord = ({String scopeId, String recordId});

/// What the server sent for a held record, `null` fields once it is deleted.
typedef SyncServerChange = ({Map<String, Object?>? fields});

/// Commands that writes held back so an undo can withdraw them before any
/// request carries them. All held commands share one end, so they are
/// released together. Lives only in memory: after a restart nothing is held.
class SyncCommandHolds {
  SyncCommandHolds(this._clock);

  final Clock _clock;
  final _withdrawableRecords = <String, SyncHeldRecord>{};
  final _serverChanges = <String, SyncServerChange>{};
  DateTime? _end;

  /// Holds the commands, given by id with the record each targets, and moves
  /// the shared end to at least [duration] from now for every held command.
  void hold(Map<String, SyncHeldRecord> commandRecords, Duration duration) {
    _withdrawableRecords.addAll(commandRecords);
    final end = _clock.now().add(duration);
    if (_end case final currentEnd? when currentEnd.isAfter(end)) {
      return;
    }
    _end = end;
  }

  /// Moves the shared end like [hold] without holding new commands. Returns
  /// `false` without any change when no command is held.
  bool extend(Duration duration) {
    if (remaining() == null) {
      return false;
    }
    hold(const {}, duration);
    return true;
  }

  /// The time until the held commands may be sent, `null` when none waits.
  Duration? remaining() {
    final end = _end;
    if (end == null || _withdrawableRecords.isEmpty) {
      return null;
    }
    final remaining = end.difference(_clock.now());
    return remaining > Duration.zero ? remaining : null;
  }

  /// The commands that rounds leave out until the shared end.
  Set<String> heldCommandIds() =>
      remaining() == null ? const {} : withdrawableCommandIds();

  /// Whether commands whose hold has ended still wait for a request to carry
  /// them.
  bool hasReleasedCommands() =>
      _withdrawableRecords.isNotEmpty && remaining() == null;

  /// The commands that no request has carried since they were held.
  Set<String> withdrawableCommandIds() => {..._withdrawableRecords.keys};

  /// Ends the hold at once and returns whether commands were held. They stay
  /// withdrawable until a request carries them.
  bool release() {
    final wasHolding = remaining() != null;
    _end = null;
    return wasHolding;
  }

  /// Whether no request has carried any of [commandIds] since they were held.
  bool canWithdraw(Iterable<String> commandIds) =>
      commandIds.every(_withdrawableRecords.containsKey);

  /// Remembers the change only while a withdrawable command targets the
  /// record.
  void rememberServerChange(String recordId, SyncServerChange change) {
    if (_withdrawableRecords.values.any(
      (record) => record.recordId == recordId,
    )) {
      _serverChanges[recordId] = change;
    }
  }

  /// Remembers every held record of [scopeId] missing in [recordIds], the
  /// full state of the scope, as deleted.
  void rememberFullState(String scopeId, Set<String> recordIds) {
    for (final record in _withdrawableRecords.values) {
      if (record.scopeId == scopeId && !recordIds.contains(record.recordId)) {
        _serverChanges[record.recordId] = (fields: null);
      }
    }
  }

  /// The last change of the server to the record while it was held.
  SyncServerChange? serverChangeOf(String recordId) => _serverChanges[recordId];

  void forget(Iterable<String> commandIds) {
    commandIds.forEach(_withdrawableRecords.remove);
    if (_withdrawableRecords.isEmpty) {
      _end = null;
    }
    final heldRecordIds = {
      for (final record in _withdrawableRecords.values) record.recordId,
    };
    _serverChanges.removeWhere(
      (recordId, _) => !heldRecordIds.contains(recordId),
    );
  }

  /// Ends the hold of every command that targets one of [recordIds]; none of
  /// them can be withdrawn any more.
  void forgetRecords(Set<String> recordIds) => forget([
    for (final MapEntry(key: commandId, value: record)
        in _withdrawableRecords.entries)
      if (recordIds.contains(record.recordId)) commandId,
  ]);

  void clear() {
    _withdrawableRecords.clear();
    _serverChanges.clear();
    _end = null;
  }
}
