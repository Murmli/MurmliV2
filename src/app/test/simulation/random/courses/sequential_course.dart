import '../../checks/device_observation.dart';
import '../../checks/run_checks.dart';
import '../../device/simulated_device.dart';
import '../../recording/sync_book.dart';
import '../random_step.dart';
import 'drawn_step.dart';
import 'run_course.dart';

/// One device acts at a time.
class SequentialCourse extends RunCourse {
  SequentialCourse(super.parts);

  late RunChecks _checks;

  @override
  void startChecks() => _checks = RunChecks(
    parts.simulation.book,
    onRejection: parts.counts.rejections.add,
  );

  @override
  void checkAccountEnd() => _checks.checkAccountEnd();

  @override
  Future<void> checkStart(SimulatedDevice device) => _check(device);

  @override
  Future<void> takeSteps(Iterable<DrawnStep> steps) async {
    for (final drawn in steps) {
      final (
        :number,
        :step,
        :serverEvent,
        :hasClockJump,
        :databaseEvent,
        :accountDeletion,
        fault: _,
        clockChange: _,
        hold: _,
      ) = drawn;
      position = 'step $number';
      if (hasClockJump) {
        await jumpClock(origin: position);
      }
      if (databaseEvent != null) {
        await takeDatabaseEvent(databaseEvent, origin: position);
      }
      if (accountDeletion != null) {
        await replaceAccount(accountDeletion, origin: position);
      }
      await parts.simulation.clock.advance(step.clockAdvance);
      if (serverEvent != null) {
        serverEvents.readAnswers();
        await takeServerEvent(serverEvent, origin: 'step $number, server: ');
      }
      final device = pickTarget(step.device, parts.devices);
      final clockChange = pickLastClockChange([
        drawn,
      ], current: device.clockOffset);
      if (clockChange != null) {
        changeClock(device, clockChange);
      }
      await takeStep(
        device,
        drawn,
        origin:
            'step $number, +${step.clockAdvance.inMilliseconds} ms, '
            '${device.name}: '
            '${clockChange == null ? '' : 'clock set to ${clockChange.name}, '}',
      );
      await _check(device);
      parts.simulation.guard.throwIfViolated();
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
  void noteServerWrite(RecordedResult result) =>
      _checks.noteServerWrite(result);

  Future<void> _check(SimulatedDevice device) async =>
      _checks.checkStep(await observeDevice(device));
}
