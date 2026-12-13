import 'package:clock/clock.dart';

/// Commands that writes held back so an undo can withdraw them before any
/// request carries them. All held commands share one end, so they are
/// released together. Lives only in memory: after a restart nothing is held.
class SyncCommandHolds {
  SyncCommandHolds(this._clock);

  final Clock _clock;
  final _withdrawableIds = <String>{};
  DateTime? _end;

  /// Holds [commandIds] and moves the shared end to at least [duration] from
  /// now for every held command.
  void hold(Iterable<String> commandIds, Duration duration) {
    _withdrawableIds.addAll(commandIds);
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
    hold(const [], duration);
    return true;
  }

  /// The time until the held commands may be sent, `null` when none waits.
  Duration? remaining() {
    final end = _end;
    if (end == null || _withdrawableIds.isEmpty) {
      return null;
    }
    final remaining = end.difference(_clock.now());
    return remaining > Duration.zero ? remaining : null;
  }

  /// The commands that rounds leave out until the shared end.
  Set<String> heldCommandIds() =>
      remaining() == null ? const {} : {..._withdrawableIds};

  /// Whether commands whose hold has ended still wait for a request to carry
  /// them.
  bool hasReleasedCommands() =>
      _withdrawableIds.isNotEmpty && remaining() == null;

  /// The commands that no request has carried since they were held.
  Set<String> withdrawableCommandIds() => {..._withdrawableIds};

  /// Ends the hold at once and returns whether commands were held. They stay
  /// withdrawable until a request carries them.
  bool release() {
    final wasHolding = remaining() != null;
    _end = null;
    return wasHolding;
  }

  /// Whether no request has carried any of [commandIds] since they were held.
  bool canWithdraw(Iterable<String> commandIds) =>
      commandIds.every(_withdrawableIds.contains);

  void forget(Iterable<String> commandIds) =>
      _withdrawableIds.removeAll(commandIds);

  void clear() {
    _withdrawableIds.clear();
    _end = null;
  }
}
