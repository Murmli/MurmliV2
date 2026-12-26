import '../../checks/device_observation.dart';
import '../../device/simulated_device.dart';
import '../../environment/simulation_bootstrap.dart';
import '../../recording/sync_book.dart';
import '../device_actions.dart';
import '../disturbances/random_clock.dart';
import '../run_counts.dart';
import '../server_events/clock_jump_effects.dart';
import '../server_events/random_clock_jump.dart';
import '../server_events/random_server_event.dart';
import '../server_events/server_events.dart';
import 'drawn_step.dart';

/// What the courses of all modes act on.
typedef RunParts = ({
  SimulationBootstrap simulation,
  List<SimulatedDevice> devices,
  DeviceActions actions,
  ServerEvents serverEvents,
  List<String> protocol,
  RunCounts counts,
});

/// How the devices of one mode take the drawn steps and which checks follow.
abstract class RunCourse {
  RunCourse(this.parts);

  final RunParts parts;

  /// Where the run is, for a failure.
  String position = 'the first sync';

  int? _exchangeCountAtJump;

  /// Has to run after the first sync of [device].
  Future<void> checkStart(SimulatedDevice device);

  Future<void> takeSteps(Iterable<DrawnStep> steps);

  /// Expects devices whose last exchange came after every change.
  void checkEnd(List<DeviceObservation> devices);

  /// Has to run before the actions that follow the change.
  void noteClockChange(String deviceName);

  /// Has to run right after the write.
  void noteServerWrite(RecordedResult result);

  /// Has to run right after the cleanup that follows the jump.
  void noteClockJump();

  /// Has to run while no request is open. The [origin] starts the line of the
  /// protocol.
  Future<void> jumpClock({required String origin}) async {
    final SimulationBootstrap(:clock, :book) = parts.simulation;
    parts.protocol.add(
      '$origin: all clocks jump ${clockJump.inMinutes} min ahead, then the '
      'server cleans up',
    );
    await clock.jump(clockJump);
    _exchangeCountAtJump = book.exchanges.length;
    book.noteClockJump();
    noteClockJump();
    parts.counts.clockJumps.add(ClockJumpEffect.clockJump);
  }

  /// Has to run once, at the end of the run.
  void countJumpEffects() => effectsIn(
    parts.simulation.book.exchanges,
    exchangeCountAtJump: _exchangeCountAtJump,
  ).forEach(parts.counts.clockJumps.add);

  void changeClock(SimulatedDevice device, ClockOffset offset) {
    device.clockOffset = offset.duration;
    noteClockChange(device.name);
    parts.counts.clockChanges.add(offset);
  }

  /// The [origin] starts the line of the protocol.
  Future<void> takeServerEvent(
    RandomServerEvent drawn, {
    required String origin,
  }) async {
    final (
      :protocol,
      :counts,
      :serverEvents,
      simulation: _,
      devices: _,
      actions: _,
    ) = parts;
    final event = serverEvents.plan(drawn);
    if (event == null) {
      return;
    }
    final line = protocol.length;
    protocol.add('$origin${event.description}');
    counts.serverEvents.add(event.kind);
    final result = await serverEvents.run(event);
    protocol[line] += ', ${result.status.name}';
    counts.serverWriteResults.add(result.status);
    noteServerWrite(result);
  }

  /// The [origin] starts the line of the protocol.
  Future<void> takeStep(
    SimulatedDevice device,
    DrawnStep drawn, {
    required String origin,
  }) async => runAction(await planStep(device, drawn), origin: origin);

  Future<PlannedAction> planStep(SimulatedDevice device, DrawnStep drawn) =>
      parts.actions.plan(device, drawn.step, drawn.fault);

  Future<void> runAction(PlannedAction action, {required String origin}) async {
    final (
      :protocol,
      :counts,
      simulation: _,
      devices: _,
      actions: _,
      serverEvents: _,
    ) = parts;
    final fault = action.fault;
    final line = protocol.length;
    protocol.add(
      '$origin${action.description}'
      '${fault == null ? '' : ', fault ${fault.name}'}',
    );
    counts.actions.add(action.kind);
    final effective = await action.run();
    if (effective != null) {
      counts.faults.add(effective);
    } else if (fault != null) {
      protocol[line] += ' without effect';
    }
  }
}
