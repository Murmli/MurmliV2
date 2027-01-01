import '../../checks/device_observation.dart';
import '../../checks/membership/sharing_attempt.dart';
import '../../checks/run_checks.dart';
import '../../device/simulated_device.dart';
import '../../recording/sync_book.dart';
import '../random_step.dart';
import 'drawn_step.dart';
import 'run_course.dart';

/// One device acts at a time.
class SequentialCourse extends RunCourse {
  SequentialCourse(super.parts, {required super.parking});

  late final _checks = RunChecks(
    parts.simulation.book,
    onRejection: parts.counts.rejections.add,
    onSharingEffect: parts.counts.sharing.effects.add,
  );

  @override
  void endAccount(String userName) => _checks.endAccount(userName);

  @override
  Future<void> checkDevice(SimulatedDevice device) async =>
      _checks.checkStep(await observeDevice(device));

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
        :sharing,
        :accountAccess,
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
        readAnswersForServerEvents();
        await takeServerEvent(serverEvent, origin: position);
      }
      if (accountAccess != null) {
        await changeAccountAccess(accountAccess, origin: position);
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
      await checkDevice(device);
      if (sharing != null) {
        await share(device, sharing, origin: '$position, ${device.name}');
      }
      parts.simulation.guard.throwIfViolated();
    }
  }

  @override
  void noteAttempt(
    SharingAttempt attempt, {
    required SimulatedDevice device,
    required DeviceObservation observation,
    required int begin,
  }) => _checks
    ..checkStep(observation)
    ..checkSharing(
      attempt,
      device: observation,
      serverTime: parts.simulation.clock.now,
    );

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
}
