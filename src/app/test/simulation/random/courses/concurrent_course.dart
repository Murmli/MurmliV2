import 'dart:collection';

import '../../checks/concurrent/concurrent_checks.dart';
import '../../checks/device_observation.dart';
import '../../checks/membership/sharing_attempt.dart';
import '../../device/simulated_device.dart';
import '../../environment/request_hold.dart';
import '../../recording/sync_book.dart';
import '../device_actions.dart';
import '../disturbances/random_hold.dart';
import '../run_counts.dart';
import 'drawn_step.dart';
import 'run_course.dart';
import 'step_batch.dart';

/// The devices take their steps of a batch at the same time, each its own in
/// their order. A held round overlaps the following step of its device. What a
/// device does to its shared lists follows its step, but only once its held
/// round has ended.
class ConcurrentCourse extends RunCourse {
  ConcurrentCourse(super.parts, {required super.parking});

  late final _checks = ConcurrentChecks(
    parts.simulation.book,
    onRejection: parts.counts.rejections.add,
    onSharingEffect: parts.counts.sharing.effects.add,
    onSharingOverlap: parts.counts.sharing.overlaps.add,
  );
  var _hasFailedStep = false;

  @override
  void endAccount(String userName) => _checks.endAccount(userName);

  @override
  Future<void> checkDevice(SimulatedDevice device) async {
    _noteStep(device);
    _checks.checkBatch([await observeDevice(device)]);
  }

  @override
  void noteAttempt(
    SharingAttempt attempt, {
    required SimulatedDevice device,
    required DeviceObservation observation,
    required int begin,
  }) {
    _noteStep(device);
    _checks.noteAttempt(
      attempt,
      begin: begin,
      device: observation,
      serverTime: parts.simulation.clock.now,
    );
  }

  @override
  Future<void> takeSteps(Iterable<DrawnStep> steps) async {
    for (final batch in batchesOf(steps)) {
      await _takeBatch(batch);
    }
  }

  @override
  void checkEnd(List<DeviceObservation> devices) => _checks.checkEnd(devices);

  @override
  void noteClockChange(String deviceName) =>
      _checks.noteClockChange(deviceName);

  @override
  void noteClockJump() => _checks.noteClockJump();

  @override
  void noteServerSnapshot() => _checks.noteServerSnapshot();

  @override
  void noteServerRestore() => _checks.noteServerRestore();

  @override
  void noteServerWrite(RecordedResult result, {required String userName}) =>
      _checks.noteServerWrite(result, userName: userName);

  Future<void> _takeBatch(StepBatch batch) async {
    final (:simulation, :devices, :protocol, :counts) = parts;
    final StepBatch(:firstNumber, :lastNumber, :clockAdvance) = batch;
    position = 'steps $firstNumber to $lastNumber';
    if (batch.hasClockJump) {
      await jumpClock(origin: position);
    }
    if (batch.databaseEvent case final event?) {
      await takeDatabaseEvent(event, origin: position);
    }
    if (batch.accountDeletion case final deletion?) {
      await replaceAccount(deletion, origin: position);
    }
    protocol.add('$position, +${clockAdvance.inMilliseconds} ms');
    await simulation.clock.advance(clockAdvance);
    for (final device in devices) {
      final clockChange = pickLastClockChange(
        batch.stepsOf(device, devices),
        current: device.clockOffset,
      );
      if (clockChange != null) {
        changeClock(device, clockChange);
        protocol.add('${device.name}: clock set to ${clockChange.name}');
      }
    }
    readAnswersForServerEvents();
    // Also waits for the others when one fails.
    await Future.wait([
      _takeServerEvents(batch),
      _takeAccountAccessChanges(batch),
      for (final device in devices)
        _takeDeviceSteps(device, batch.stepsOf(device, devices)),
    ]);
    for (final device in devices) {
      await device.settle();
    }
    counts.batches.add(
      simulation.book.openExchanges.takeOverlap()
          ? BatchOverlap.overlapping
          : BatchOverlap.separate,
    );
    simulation.book.openExchanges.takeRequestOverlaps().forEach(
      counts.requests.add,
    );
    _checks.checkBatch([
      for (final device in devices) await observeDevice(device),
    ]);
    simulation.guard.throwIfViolated();
  }

  Future<void> _takeServerEvents(StepBatch batch) async {
    for (final drawn in batch.steps) {
      if (drawn.serverEvent case final serverEvent?) {
        final origin = 'step ${drawn.number}';
        await _noteFailure(
          '$origin, server',
          () => takeServerEvent(serverEvent, origin: origin),
        );
      }
    }
  }

  Future<void> _takeAccountAccessChanges(StepBatch batch) async {
    for (final drawn in batch.steps) {
      if (drawn.accountAccess case final accountAccess?) {
        final origin = 'step ${drawn.number}';
        await _noteFailure(
          '$origin, rights',
          () => changeAccountAccess(accountAccess, origin: origin),
        );
      }
    }
  }

  Future<void> _takeDeviceSteps(
    SimulatedDevice device,
    List<DrawnStep> steps,
  ) async {
    final remaining = Queue.of(steps);
    while (remaining.isNotEmpty) {
      final drawn = remaining.removeFirst();
      final origin = _originOf(drawn, device);
      final taken = [drawn];
      await _noteFailure(origin, () async {
        final action = await planStep(device, drawn);
        final point = drawn.hold;
        if (point == null ||
            remaining.isEmpty ||
            !canHoldRoundOf(action.kind)) {
          await runAction(action, origin: '$origin: ');
          return;
        }
        final heldRoundAction = await _runHeld(
          device,
          action,
          point,
          held: drawn,
          following: remaining.first,
        );
        if (heldRoundAction != HeldRoundAction.none) {
          taken.add(remaining.removeFirst());
        }
        parts.counts
          ..heldRounds.add(point)
          ..heldRoundActions.add(heldRoundAction);
      });
      _noteStep(device);
      for (final step in taken) {
        if (step.sharing case final sharing?) {
          final sharingOrigin = _originOf(step, device);
          await _noteFailure(
            sharingOrigin,
            () => share(device, sharing, origin: sharingOrigin),
          );
        }
      }
    }
  }

  /// Takes the [following] step while the round of [action] is held, if it can
  /// overlap one.
  Future<HeldRoundAction> _runHeld(
    SimulatedDevice device,
    PlannedAction action,
    HoldPoint point, {
    required DrawnStep held,
    required DrawnStep following,
  }) async {
    var heldRoundAction = HeldRoundAction.none;
    await device.holdRound(
      point,
      step: () => runAction(
        action,
        origin: '${_originOf(held, device)}, held ${point.name}: ',
      ),
      meanwhile: () async {
        final next = await planStep(device, following);
        heldRoundAction = heldRoundActionOf(next.kind);
        if (heldRoundAction == HeldRoundAction.none) {
          return;
        }
        final nextOrigin =
            '${_originOf(following, device)}, during step ${held.number}';
        await _noteFailure(
          nextOrigin,
          () => runAction(next, origin: '$nextOrigin: '),
        );
        _noteStep(device);
      },
    );
    return heldRoundAction;
  }

  String _originOf(DrawnStep drawn, SimulatedDevice device) =>
      'step ${drawn.number}, ${device.name}';

  /// Keeps the position of the first step that fails.
  Future<void> _noteFailure(
    String origin,
    Future<void> Function() takeStep,
  ) async {
    try {
      await takeStep();
    } on Object {
      if (!_hasFailedStep) {
        _hasFailedStep = true;
        position = origin;
      }
      rethrow;
    }
  }

  void _noteStep(SimulatedDevice device) => _checks.noteStep(
    device.name,
    isSignedIn: device.account != null,
    queuedCommandIds: [
      for (final command in device.ledger.openCommands) command.id,
    ],
  );
}
