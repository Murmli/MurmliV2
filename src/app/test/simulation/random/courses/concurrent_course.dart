import '../../checks/concurrent/concurrent_checks.dart';
import '../../checks/device_observation.dart';
import '../../device/simulated_device.dart';
import '../run_counts.dart';
import 'drawn_step.dart';
import 'run_course.dart';
import 'step_batch.dart';

/// The devices take their steps of a batch at the same time, each its own in
/// their order.
class ConcurrentCourse extends RunCourse {
  ConcurrentCourse(super.parts);

  late final _checks = ConcurrentChecks(
    parts.simulation.book,
    onRejection: parts.counts.rejections.add,
  );
  var _hasFailedStep = false;

  @override
  Future<void> checkStart(SimulatedDevice device) async {
    _noteStep(device);
    _checks.checkBatch([await observeDevice(device)]);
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

  Future<void> _takeBatch(StepBatch batch) async {
    final (:simulation, :devices, :protocol, :counts, actions: _) = parts;
    final StepBatch(:firstNumber, :lastNumber, :clockAdvance) = batch;
    position = 'steps $firstNumber to $lastNumber';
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
    // Also waits for the other devices when one fails.
    await Future.wait([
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
    _checks.checkBatch([
      for (final device in devices) await observeDevice(device),
    ]);
    simulation.guard.throwIfViolated();
  }

  Future<void> _takeDeviceSteps(
    SimulatedDevice device,
    List<DrawnStep> steps,
  ) async {
    for (final drawn in steps) {
      final origin = 'step ${drawn.number}, ${device.name}';
      try {
        await takeStep(device, drawn, origin: '$origin: ');
        _noteStep(device);
      } on Object {
        if (!_hasFailedStep) {
          _hasFailedStep = true;
          position = origin;
        }
        rethrow;
      }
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
