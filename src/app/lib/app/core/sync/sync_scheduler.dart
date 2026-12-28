import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../authentication/signed_in_account_provider.dart';
import '../lifecycle/app_foreground_provider.dart';
import '../network/network_available_provider.dart';
import '../time/clock_provider.dart';
import '../time/retry_backoff.dart';
import 'sync_activity.dart';
import 'sync_core.dart';
import 'sync_random_provider.dart';
import 'sync_round_outcome.dart';

part 'sync_scheduler.g.dart';

const _defaultPollInterval = Duration(seconds: 60);
const _connectedPollInterval = Duration(minutes: 10);
const _writeDelay = Duration(milliseconds: 300);
const _nudgePause = Duration(seconds: 2);

@Riverpod(keepAlive: true)
SyncScheduler syncScheduler(Ref ref) {
  final scheduler = SyncScheduler(
    core: ref.watch(syncCoreProvider),
    clock: ref.watch(appClockProvider),
    random: ref.watch(syncRandomProvider),
  );
  ref
    ..onDispose(scheduler._dispose)
    ..listen(appForegroundProvider, (_, inForeground) {
      if (inForeground) {
        scheduler._enterForeground();
      } else {
        scheduler._enterBackground();
      }
    }, fireImmediately: true)
    ..listen(
      networkAvailableProvider,
      (_, available) => scheduler._changeNetworkAvailability(available),
      fireImmediately: true,
    )
    ..listen(signedInAccountProvider, (previous, next) {
      if (next != null) {
        // The listener of syncCoreProvider may run after this one, and a
        // round only waits for an account change that has already begun.
        scheduleMicrotask(scheduler._signIn);
      } else if (previous != null) {
        scheduler._signOut();
      }
    }, fireImmediately: true);
  return scheduler;
}

enum _Wait { write, nudge, hold, poll, backoff, server }

enum _FollowUp { none, write, forced }

class _ScopeSync {
  _ScopeSync(this.scopeId, this.accountSession);

  final String scopeId;
  final Object? accountSession;
  final done = Completer<bool>();

  /// The last command of the scope that the next round finds in the queue for
  /// certain. One queued later may have missed the round and gets another.
  var lastSequence = 0;
}

/// The only caller of [SyncCore.runRound]: runs rounds after sign-in, on
/// returning to the foreground, after writes, when the network returns, on
/// polls, after failures, when held commands are released, on [syncNow] and
/// [syncScope], and when the live connection is established or nudges. While it
/// is connected, polls are rare.
/// No timer runs in the background.
/// One round sequence runs at a time and at most one round timer is pending.
class SyncScheduler {
  SyncScheduler({
    required this._core,
    required this._clock,
    required Random random,
  }) : _backoff = RetryBackoff(random) {
    _commandsQueuedSubscription = _core.commandsQueued.listen(
      _onCommandsQueued,
    );
  }

  final SyncCore _core;
  final Clock _clock;
  final RetryBackoff _backoff;
  late final StreamSubscription<Duration?> _commandsQueuedSubscription;
  final _activity = ValueNotifier(SyncActivity.stopped);
  final _liveConnectionWanted = ValueNotifier(false);
  Timer? _timer;
  _Wait? _wait;
  var _halted = true;
  var _running = false;
  var _followUp = _FollowUp.none;
  var _disposed = false;
  var _inForeground = true;
  var _networkAvailable = true;
  var _finishingInBackground = false;
  var _liveConnected = false;
  var _nudgedDuringRound = false;
  var _runningForNudge = false;
  DateTime? _nudgedRoundEnd;
  var _pollInterval = _defaultPollInterval;
  DateTime? _serverWaitUntil;
  Completer<void>? _nextRoundDone;
  final _scopeSyncs = <_ScopeSync>[];

  ValueListenable<SyncActivity> get activity => _activity;

  /// Whether a live connection should exist: while signed in and in the
  /// foreground, and after going to the background until the last round ends.
  ValueListenable<bool> get liveConnectionWanted => _liveConnectionWanted;

  /// Runs a round for what changed before the connection was established.
  void liveConnected() {
    if (_disposed || _halted || _liveConnected) {
      return;
    }
    _liveConnected = true;
    if (_canRunLiveRound()) {
      _runOrFollowUp(_FollowUp.write);
    }
    _publishState();
  }

  /// Runs no round at once: a server that shuts down spreads the reconnects of
  /// its devices, which must not all sync at the same moment instead.
  void liveDisconnected() {
    if (_disposed || !_liveConnected) {
      return;
    }
    _liveConnected = false;
    if (_wait == _Wait.poll) {
      _schedule(_pollInterval, _Wait.poll);
    }
    _publishState();
  }

  /// Runs a round for a change on the server, at the earliest 2 s after the
  /// last round a nudge caused. A round that is due anyway covers the nudge.
  void liveNudged() {
    if (_disposed || _halted || !_canRunLiveRound()) {
      return;
    }
    if (_running) {
      _nudgedDuringRound = true;
      return;
    }
    final pause = _nudgePauseRemaining();
    if (pause > Duration.zero) {
      _schedule(pause, _Wait.nudge);
    } else {
      _runNudgedRound();
    }
  }

  /// Runs a round now, also during the backoff after failures, and completes
  /// when it has finished. Completes at once without a round while the
  /// server asked to wait.
  Future<void> syncNow() {
    if (_disposed || _serverWaitRemaining() != null) {
      return Future.value();
    }
    final done = (_nextRoundDone ??= Completer()).future;
    _runOrFollowUp(_FollowUp.forced);
    return done;
  }

  /// Runs rounds until no command of the scope waits, also during the backoff
  /// after failures, and releases the held commands of all scopes for them.
  /// Returns `false` when a round fails, the server asks to wait, a command
  /// that was sent or an earlier one keeps waiting, or the account changes;
  /// only the usual rounds go on then.
  Future<bool> syncScope(String scopeId) async {
    final scopeSync = _ScopeSync(scopeId, _core.accountSession);
    final result = await _resultOf(scopeSync);
    if (_disposed) {
      return false;
    }
    if (result != null) {
      return result;
    }
    if (_serverWaitRemaining() != null) {
      return false;
    }
    _scopeSyncs.add(scopeSync);
    _runOrFollowUp(_FollowUp.none);
    return scopeSync.done.future;
  }

  void _signIn() {
    if (_disposed) {
      return;
    }
    _halted = false;
    _forgetLiveState();
    _backoff.reset();
    _serverWaitUntil = null;
    _runOrFollowUp(_FollowUp.forced);
  }

  void _signOut() {
    _halted = true;
    _cancelTimer();
    _forgetLiveState();
    _serverWaitUntil = null;
    _publishState();
  }

  void _enterForeground() {
    if (_inForeground) {
      return;
    }
    _inForeground = true;
    if (!_disposed && !_halted) {
      if (_serverWaitRemaining() case final serverWait?) {
        _schedule(serverWait, _Wait.server);
      } else {
        _runOrFollowUp(_FollowUp.forced);
      }
    }
    _publishState();
  }

  void _enterBackground() {
    if (!_inForeground) {
      return;
    }
    _inForeground = false;
    _finishingInBackground = true;
    _cancelTimer();
    final releasedHeldCommands = _core.releaseHeldCommands();
    if (!_running) {
      unawaited(_runLastRoundIfCommandsWait());
    } else if (releasedHeldCommands) {
      _runOrFollowUp(_FollowUp.write);
    }
    _publishState();
  }

  Future<void> _runLastRoundIfCommandsWait() async {
    final commandsWait = await _core.pendingCommandCount().then(
      (count) => count > 0,
      onError: (Object _) => false,
    );
    if (commandsWait &&
        !_disposed &&
        !_inForeground &&
        !_running &&
        !_halted &&
        _serverWaitRemaining() == null) {
      _runOrFollowUp(_FollowUp.forced);
    } else if (!_running) {
      _finishingInBackground = false;
      _publishState();
    }
  }

  void _changeNetworkAvailability(bool available) {
    final returned = available && !_networkAvailable;
    _networkAvailable = available;
    if (returned &&
        !_disposed &&
        !_halted &&
        _inForeground &&
        _serverWaitRemaining() == null) {
      _runOrFollowUp(_FollowUp.forced);
    }
    _publishState();
  }

  Future<void> _dispose() async {
    _disposed = true;
    _cancelTimer();
    _failScopeSyncs();
    _liveConnectionWanted.value = false;
    await _commandsQueuedSubscription.cancel();
    _activity.dispose();
    _liveConnectionWanted.dispose();
  }

  // A write during a backoff or a wait asked for by the server waits for it,
  // so writes do not hammer a failing server. A held write leaves the pending
  // round of a write or nudge alone, the round after it waits for the held
  // commands.
  void _onCommandsQueued(Duration? hold) {
    if (_halted || _wait == _Wait.backoff || _serverWaitRemaining() != null) {
      return;
    }
    final heldRemaining = hold == null ? null : _core.heldCommandsRemaining();
    if (heldRemaining == null) {
      if (_running) {
        _runOrFollowUp(_FollowUp.write);
      } else {
        _schedule(_writeDelay, _Wait.write);
      }
    } else if (!_running && _wait != _Wait.write && _wait != _Wait.nudge) {
      _schedule(heldRemaining, _Wait.hold);
    }
  }

  /// Whether a round for the live connection may run now or follow the running
  /// one. Any other pending wait covers it or must not be cut short.
  bool _canRunLiveRound() =>
      _inForeground &&
      switch (_wait) {
        null || _Wait.hold || _Wait.poll => true,
        _Wait.write || _Wait.nudge || _Wait.backoff || _Wait.server => false,
      };

  /// Never more than the whole pause, also after the clock was set back.
  Duration _nudgePauseRemaining() {
    final end = _nudgedRoundEnd;
    if (end == null) {
      return Duration.zero;
    }
    final remaining = _nudgePause - _clock.now().difference(end);
    return remaining > _nudgePause ? _nudgePause : remaining;
  }

  void _runNudgedRound() {
    _runningForNudge = true;
    _runOrFollowUp(_FollowUp.none);
  }

  void _forgetLiveState() {
    _liveConnected = false;
    _nudgedDuringRound = false;
    _runningForNudge = false;
    _nudgedRoundEnd = null;
  }

  void _runOrFollowUp(_FollowUp followUp) {
    if (!_running) {
      _cancelTimer();
      _running = true;
      unawaited(_runRounds());
    } else if (followUp.index > _followUp.index) {
      _followUp = followUp;
    }
    _publishState();
  }

  Future<void> _runRounds() async {
    try {
      while (await _runRound()) {}
    } finally {
      _running = false;
      _finishingInBackground = false;
      if (_runningForNudge) {
        _runningForNudge = false;
        _nudgedRoundEnd = _clock.now();
      }
      _nextRoundDone?.complete();
      _nextRoundDone = null;
      _failScopeSyncs();
      _publishState();
    }
  }

  /// Returns whether the next round runs at once. Nothing after the last
  /// await yields, so no trigger slips in between this decision and the
  /// reset of `_running`.
  Future<bool> _runRound() async {
    _followUp = _FollowUp.none;
    _nudgedDuringRound = false;
    final done = _nextRoundDone;
    _nextRoundDone = null;
    final coveredScopeSyncs = {..._scopeSyncs};
    final outcome = await _core.runRound(
      releaseHeldCommands: coveredScopeSyncs.isNotEmpty,
    );
    done?.complete();
    if (_disposed) {
      return false;
    }
    for (final scopeSync in [..._scopeSyncs]) {
      final result = await _resultOf(
        scopeSync,
        coveringRound: coveredScopeSyncs.contains(scopeSync) ? outcome : null,
      );
      if (result != null && _scopeSyncs.remove(scopeSync)) {
        scopeSync.done.complete(result);
      }
    }
    if (_disposed) {
      return false;
    }
    final pollInterval =
        outcome == const SyncRoundOutcome.completed(runAgainImmediately: false)
        ? await _core.pollInterval() ?? _defaultPollInterval
        : null;
    if (_disposed) {
      return false;
    }
    switch (outcome) {
      case SyncRoundRetryAfter(:final delay):
        if (!_halted) {
          _serverWaitUntil = _clock.now().add(delay);
          _schedule(delay, _Wait.server);
        }
        return false;
      case SyncRoundCompleted():
        _serverWaitUntil = null;
        _backoff.reset();
      case SyncRoundFailed():
        _serverWaitUntil = null;
      case SyncRoundNotSignedIn() ||
          SyncRoundAccountGone() ||
          SyncRoundAppVersionUnsupported():
        _serverWaitUntil = null;
        if (_followUp != _FollowUp.forced) {
          _halted = true;
          _forgetLiveState();
        }
    }
    if (_followUp == _FollowUp.forced || _scopeSyncs.isNotEmpty) {
      return true;
    }
    if (_halted) {
      return false;
    }
    switch (outcome) {
      case SyncRoundCompleted(runAgainImmediately: true):
        return true;
      case SyncRoundCompleted() when _followUp == _FollowUp.write:
        return true;
      case SyncRoundCompleted():
        _scheduleAfterCompletedRound(pollInterval!);
      case SyncRoundFailed():
        _schedule(_backoff.nextDelay(), _Wait.backoff);
      case SyncRoundRetryAfter() ||
          SyncRoundNotSignedIn() ||
          SyncRoundAccountGone() ||
          SyncRoundAppVersionUnsupported():
        break;
    }
    return false;
  }

  /// Whether the scope sync has succeeded or failed, `null` when it needs a
  /// round. Only a [coveringRound], one that started after the call, can fail
  /// it: a round already under way may have missed the commands.
  Future<bool?> _resultOf(
    _ScopeSync scopeSync, {
    SyncRoundOutcome? coveringRound,
  }) async {
    if (coveringRound != null && coveringRound is! SyncRoundCompleted) {
      return false;
    }
    final SyncWaitingCommands? waiting;
    try {
      waiting = await _core.waitingCommands(scopeSync.scopeId);
    } on Object {
      return false;
    }
    if (!identical(scopeSync.accountSession, _core.accountSession)) {
      return false;
    }
    if (waiting == null) {
      return true;
    }
    if (coveringRound ==
            const SyncRoundOutcome.completed(runAgainImmediately: false) &&
        waiting.firstSequence <= scopeSync.lastSequence) {
      return false;
    }
    scopeSync.lastSequence = waiting.lastSequence;
    return null;
  }

  void _failScopeSyncs() {
    for (final scopeSync in _scopeSyncs) {
      scopeSync.done.complete(false);
    }
    _scopeSyncs.clear();
  }

  void _scheduleAfterCompletedRound(Duration pollInterval) {
    _pollInterval = pollInterval;
    if (_core.hasReleasedHeldCommands()) {
      _schedule(_writeDelay, _Wait.write);
      return;
    }
    if (_nudgedDuringRound) {
      _schedule(_nudgePause, _Wait.nudge);
      return;
    }
    final nextPoll = _liveConnected && pollInterval < _connectedPollInterval
        ? _connectedPollInterval
        : pollInterval;
    final heldRemaining = _core.heldCommandsRemaining();
    if (heldRemaining != null && heldRemaining < nextPoll) {
      _schedule(heldRemaining, _Wait.hold);
    } else {
      _schedule(nextPoll, _Wait.poll);
    }
  }

  // In the background no timer starts; a wait asked for by the server lives
  // on in _serverWaitUntil.
  void _schedule(Duration delay, _Wait wait) {
    _cancelTimer();
    if (_inForeground) {
      _wait = wait;
      _timer = Timer(delay, () {
        _timer = null;
        _wait = null;
        if (wait == _Wait.server) {
          _serverWaitUntil = null;
        }
        if (wait == _Wait.nudge) {
          _runNudgedRound();
        } else {
          _runOrFollowUp(_FollowUp.forced);
        }
      });
    }
    _publishState();
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
    _wait = null;
  }

  Duration? _serverWaitRemaining() {
    final until = _serverWaitUntil;
    if (until == null) {
      return null;
    }
    final remaining = until.difference(_clock.now());
    if (remaining <= Duration.zero) {
      _serverWaitUntil = null;
      return null;
    }
    return remaining;
  }

  void _publishState() {
    if (!_disposed) {
      _activity.value = _currentActivity();
      _liveConnectionWanted.value =
          !_halted && (_inForeground || _finishingInBackground);
    }
  }

  SyncActivity _currentActivity() {
    if (_running) {
      return SyncActivity.syncing;
    }
    if (_halted) {
      return SyncActivity.stopped;
    }
    if (_wait == _Wait.server || _serverWaitRemaining() != null) {
      return SyncActivity.waitingForServer;
    }
    if (!_inForeground) {
      return SyncActivity.paused;
    }
    if (!_networkAvailable) {
      return SyncActivity.waitingForNetwork;
    }
    if (_wait == _Wait.backoff) {
      return SyncActivity.backingOff;
    }
    return _liveConnected ? SyncActivity.connected : SyncActivity.idle;
  }
}
