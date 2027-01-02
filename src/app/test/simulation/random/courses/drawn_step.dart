import '../../../../tool/sync_simulation/arguments.dart';
import '../../environment/network_fault.dart';
import '../../environment/request_hold.dart';
import '../account_access/random_account_access.dart';
import '../account_deletion/random_account_deletion.dart';
import '../disturbances/random_clock.dart';
import '../disturbances/random_fault.dart';
import '../disturbances/random_hold.dart';
import '../random_step.dart';
import '../server_events/random_clock_jump.dart';
import '../server_events/random_server_event.dart';
import '../server_restore/random_server_restore.dart';
import '../sharing/random_sharing.dart';

/// Everything a run draws for one step. The number counts from 1. Without a
/// clock change the run leaves the clocks as they are, without a server event
/// the server writes nothing, and without a hit every account keeps its rights.
/// All clocks jump before the step that says so, and the server takes its
/// snapshot or goes back to it before the step with that event. The account of
/// one user is deleted before the step with a deletion. The hold only applies to
/// a round that another step of the device can overlap. The device of the step
/// changes its shared lists right after it.
typedef DrawnStep = ({
  int number,
  RandomStep step,
  DrawnFault? fault,
  RandomClockChange? clockChange,
  HoldPoint? hold,
  RandomServerEvent? serverEvent,
  bool hasClockJump,
  DatabaseEvent? databaseEvent,
  RandomAccountDeletion? accountDeletion,
  RandomSharing? sharing,
  RandomAccountAccess? accountAccess,
});

/// The same steps, clocks, server events and hits on rights in every mode, but
/// every mode has its own faults.
Iterable<DrawnStep> drawSteps(
  int seed, {
  required SimulationMode mode,
  required int count,
  required RandomClockGenerator clockGenerator,
}) sync* {
  final generator = RandomStepGenerator(seed);
  final faultGenerator = RandomFaultGenerator(seed);
  final possibleFaults = faultsOf(mode);
  final holdGenerator = RandomHoldGenerator(seed);
  final serverEventGenerator = RandomServerEventGenerator(seed);
  final jumpStep = pickClockJumpStep(drawClockJump(seed), stepCount: count);
  final restoreSteps = pickRestoreSteps(
    drawServerRestore(seed),
    stepCount: count,
    hasClockJump: jumpStep != null,
  );
  final sharingGenerator = RandomSharingGenerator(seed);
  final accountAccessGenerator = RandomAccountAccessGenerator(seed);
  final accountDeletion = drawAccountDeletion(seed);
  final accountDeletionStep = pickAccountDeletionStep(
    accountDeletion,
    stepCount: count,
    clockJumpStep: jumpStep,
    hasRestore: restoreSteps != null,
  );
  for (var number = 1; number <= count; number++) {
    final clockChange = clockGenerator.next();
    final hold = pickHold(holdGenerator.next());
    yield (
      number: number,
      step: generator.next(),
      fault: pickFault(faultGenerator.next(), possible: possibleFaults),
      clockChange: clockGenerator.changesClocks ? clockChange : null,
      hold: mode == SimulationMode.overlapping ? hold : null,
      serverEvent: pickServerEvent(serverEventGenerator.next()),
      hasClockJump: number == jumpStep,
      databaseEvent: number == restoreSteps?.snapshot
          ? DatabaseEvent.snapshot
          : number == restoreSteps?.restore
          ? DatabaseEvent.restore
          : null,
      accountDeletion: number == accountDeletionStep ? accountDeletion : null,
      sharing: pickSharing(sharingGenerator.next()),
      accountAccess: pickAccountAccessHit(accountAccessGenerator.next()),
    );
  }
}

/// The last clock change the [steps] of one device demand, or null.
ClockOffset? pickLastClockChange(
  List<DrawnStep> steps, {
  required Duration current,
}) => [
  for (final drawn in steps)
    if (drawn.clockChange case final clockChange?)
      ?pickClockChange(clockChange, current: current),
].lastOrNull;
