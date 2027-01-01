import '../../checks/device_observation.dart';
import '../../checks/membership/sharing_attempt.dart';
import '../../device/simulated_device.dart';
import '../../environment/accounts/simulated_user.dart';
import '../../environment/simulation_bootstrap.dart';
import '../../recording/sync_book.dart';
import '../account_access/account_access.dart';
import '../account_access/account_access_effects.dart';
import '../account_access/random_account_access.dart';
import '../account_deletion/account_deletion.dart';
import '../account_deletion/random_account_deletion.dart';
import '../device_actions.dart';
import '../disturbances/random_clock.dart';
import '../parking/parking_event.dart';
import '../parking/random_parking.dart';
import '../random_step.dart';
import '../run_counts.dart';
import '../server_events/clock_jump_effects.dart';
import '../server_events/random_clock_jump.dart';
import '../server_events/random_server_event.dart';
import '../server_events/server_events.dart';
import '../server_restore/random_server_restore.dart';
import '../server_restore/restore_effects.dart';
import '../sharing/operation_queue.dart';
import '../sharing/random_sharing.dart';
import '../sharing/sharing_actions.dart';
import 'drawn_step.dart';

/// What the courses of all modes act on.
typedef RunParts = ({
  SimulationBootstrap simulation,
  List<SimulatedDevice> devices,
  List<String> protocol,
  RunCounts counts,
});

/// How the devices of one mode take the drawn steps and which checks follow.
abstract class RunCourse {
  RunCourse(this.parts, {required this.parking});

  final RunParts parts;
  final RandomParking parking;

  late final actions = DeviceActions(parts.simulation);
  late final _sharing = SharingActions(
    actions: actions,
    book: parts.simulation.book,
    protocol: parts.protocol,
    counts: parts.counts.sharing,
  );
  final _operations = OperationQueue();
  late final _accountAccess = AccountAccessChanges(
    environment: parts.simulation.environment,
    book: parts.simulation.book,
    protocol: parts.protocol,
  );

  /// Those of the current account of each user.
  final _serverEvents = <SimulatedUser, ServerEvents>{};

  /// Where the run is, for a failure.
  String position = 'the first sync';

  int? _exchangeCountAtJump;
  int? _exchangeCountAtSnapshot;
  int? _exchangeCountAtRestore;

  /// Has to run once every device of the [user] is signed in to an account none
  /// of them synced yet. Without a confirmed name the app lets nobody join.
  Future<void> startAccount(SimulatedUser user) async {
    final simulation = parts.simulation;
    final devices = devicesOf(user, parts.devices);
    _serverEvents[user] = ServerEvents(
      environment: simulation.environment,
      clock: simulation.clock,
      book: simulation.book,
      user: user,
      labels: actions.noteLabels,
    );
    for (final device in devices) {
      await device.synchronize();
      await checkDevice(device);
    }
    await actions.registerFirstList(devices.first);
    await _operate(
      devices.first,
      () => _sharing.changeDisplayName(
        devices.first,
        origin: '$position, ${devices.first.name}',
      ),
    );
  }

  /// Waits until no other device changes shared lists. The [origin] starts the
  /// line of the protocol.
  Future<void> share(
    SimulatedDevice device,
    RandomSharing drawn, {
    required String origin,
  }) => _operate(device, () => _sharing.take(device, drawn, origin: origin));

  Future<void> _operate(
    SimulatedDevice device,
    Future<SharingAttempt?> Function() operation,
  ) => _operations.run(device, () async {
    final begin = parts.simulation.book.takeTick();
    final attempt = await operation();
    if (attempt != null) {
      noteAttempt(
        attempt,
        device: device,
        observation: await observeDevice(device),
        begin: begin,
      );
    }
  });

  /// Has to run right after the [attempt] of the [device], whose requests came
  /// after the tick [begin].
  void noteAttempt(
    SharingAttempt attempt, {
    required SimulatedDevice device,
    required DeviceObservation observation,
    required int begin,
  });

  /// Has to run while no request is open. The [origin] starts the lines of the
  /// protocol.
  Future<void> replaceAccount(
    RandomAccountDeletion drawn, {
    required String origin,
  }) async {
    final (:simulation, :devices, :protocol, :counts) = parts;
    final user = await deleteAccount(
      drawn,
      simulation: simulation,
      devices: devices,
      origin: origin,
      protocol: protocol,
      counts: counts.accountDeletions,
    );
    final devicesOfUser = devicesOf(user, devices);
    for (final device in devicesOfUser) {
      await checkDevice(device);
    }
    endAccount(user.name);
    _accountAccess.noteNewAccount(user);
    for (final device in devicesOfUser) {
      await simulation.signIn(device);
    }
    await startAccount(user);
  }

  /// Has to run once every device of the user is signed out of the deleted
  /// account and was checked.
  void endAccount(String userName);

  /// Has to run after every step of [device] outside [takeSteps], while no
  /// other device acts.
  Future<void> checkDevice(SimulatedDevice device);

  Future<void> takeSteps(Iterable<DrawnStep> steps);

  /// Expects devices whose last exchange came after every change.
  void checkEnd(List<DeviceObservation> devices);

  /// Has to run before the actions that follow the change.
  void noteClockChange(String deviceName);

  /// Has to run right after the write.
  void noteServerWrite(RecordedResult result, {required String userName});

  /// Has to run right after the cleanup that follows the jump.
  void noteClockJump();

  /// One device has to park a command, whose failures come before and after the
  /// jump. Has to run while no request is open. The [origin] starts the lines of
  /// the protocol.
  Future<void> jumpClock({required String origin}) async {
    final (:simulation, :devices, :protocol, :counts) = parts;
    final SimulationBootstrap(:clock, :book) = simulation;
    final parkingEvent = ParkingEvent(
      parking,
      simulation: simulation,
      devices: devices,
      actions: actions,
      origin: origin,
      protocol: protocol,
      counts: counts.parkings,
      checkDevice: checkDevice,
    );
    await _accountAccess.allowWriting(parkingEvent.user, origin: origin);
    await parkingEvent.prepare();
    protocol.add(
      '$origin: all clocks jump ${clockJump.inMinutes} min ahead, then the '
      'server cleans up',
    );
    await clock.jump(clockJump);
    _exchangeCountAtJump = book.exchanges.length;
    book.noteClockJump();
    noteClockJump();
    counts.clockJumps.add(ClockJumpEffect.clockJump);
    await parkingEvent.finish();
  }

  /// Has to run right after the server took the snapshot.
  void noteServerSnapshot();

  /// Has to run right after the server went back to the snapshot.
  void noteServerRestore();

  /// Has to run while no request is open. The [origin] starts the line of the
  /// protocol.
  Future<void> takeDatabaseEvent(
    DatabaseEvent event, {
    required String origin,
  }) async {
    final SimulationBootstrap(:environment, :book) = parts.simulation;
    switch (event) {
      case DatabaseEvent.snapshot:
        parts.protocol.add('$origin: the server takes a snapshot');
        await environment.takeSnapshot();
        _exchangeCountAtSnapshot = book.exchanges.length;
        book.noteServerSnapshot();
        noteServerSnapshot();
        actions.noteServerSnapshot();
      case DatabaseEvent.restore:
        parts.protocol.add('$origin: the server goes back to the snapshot');
        await environment.restoreSnapshot();
        _exchangeCountAtRestore = book.exchanges.length;
        book.noteServerRestore();
        noteServerRestore();
        actions.noteServerRestore();
        parts.counts.restores.add(RestoreEffect.restore);
    }
  }

  /// Has to run once, at the end of the run.
  void countEffects() {
    final book = parts.simulation.book;
    final recordedAccess = _accountAccess.recorded;
    accountAccessChangesIn(recordedAccess)
        .forEach(parts.counts.accountAccessChanges.add);
    accountAccessOverlapsIn(
      book,
      recordedAccess,
    ).forEach(parts.counts.accountAccessOverlaps.add);
    for (final effects in [
      accountAccessEffectsIn(book, recordedAccess),
      for (final device in parts.devices) accountAccessEffectsOn(device),
    ]) {
      effects.forEach(parts.counts.accountAccessEffects.add);
    }
    final exchanges = book.exchanges;
    effectsIn(
      exchanges,
      exchangeCountAtJump: _exchangeCountAtJump,
    ).forEach(parts.counts.clockJumps.add);
    if ((_exchangeCountAtSnapshot, _exchangeCountAtRestore) case (
      final snapshot?,
      final restore?,
    )) {
      restoreEffectsIn(
        exchanges,
        exchangeCountAtSnapshot: snapshot,
        exchangeCountAtRestore: restore,
      ).forEach(parts.counts.restores.add);
    }
  }

  void changeClock(SimulatedDevice device, ClockOffset offset) {
    device.clockOffset = offset.duration;
    noteClockChange(device.name);
    parts.counts.clockChanges.add(offset);
  }

  /// Has to run before the server events of a step or batch.
  void readAnswersForServerEvents() {
    for (final serverEvents in _serverEvents.values) {
      serverEvents.readAnswers();
    }
  }

  /// The [origin] starts the line of the protocol.
  Future<void> takeServerEvent(
    RandomServerEvent drawn, {
    required String origin,
  }) async {
    final (:simulation, :protocol, :counts, devices: _) = parts;
    final user = pickTarget(drawn.user, simulation.users);
    final serverEvents = _serverEvents[user]!;
    final event = serverEvents.plan(drawn);
    if (event == null) {
      return;
    }
    final line = protocol.length;
    protocol.add('$origin, server for ${user.name}: ${event.description}');
    counts.serverEvents.add(event.kind);
    final result = await serverEvents.run(event);
    protocol[line] += ', ${result.status.name}';
    counts.serverWriteResults.add(result.status);
    noteServerWrite(result, userName: user.name);
  }

  /// Has to run once the last change has ended. The [origin] starts the line of
  /// the protocol.
  Future<void> changeAccountAccess(
    RandomAccountAccess drawn, {
    required String origin,
  }) =>
      _accountAccess.take(drawn, users: parts.simulation.users, origin: origin);

  /// The [origin] starts the line of the protocol.
  Future<void> takeStep(
    SimulatedDevice device,
    DrawnStep drawn, {
    required String origin,
  }) async => runAction(await planStep(device, drawn), origin: origin);

  Future<PlannedAction> planStep(SimulatedDevice device, DrawnStep drawn) =>
      actions.plan(device, drawn.step, drawn.fault);

  Future<void> runAction(PlannedAction action, {required String origin}) async {
    final (:protocol, :counts, simulation: _, devices: _) = parts;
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
