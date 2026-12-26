import 'dart:math';

import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../checks/run_checks.dart';
import '../device/device_snapshot.dart';
import '../device/simulated_device.dart';
import '../environment/network_fault.dart';
import '../environment/simulation_bootstrap.dart';
import '../environment/simulation_environment.dart';
import 'device_actions.dart';
import 'occurrence_counts.dart';
import 'random_fault.dart';
import 'random_step.dart';

const _failureProtocolLength = 20;

/// Lets three devices of a new user act at random and expects all of them to
/// end up equal to a fresh device. Adds the actions and the faults that took
/// effect to the totals.
Future<void> runRandomly(
  SimulationEnvironment environment, {
  required int seed,
  required int steps,
  required OccurrenceCounts<RandomAction> actionTotals,
  required OccurrenceCounts<NetworkFault> faultTotals,
}) async {
  final protocol = <String>[];
  final actionCounts = OccurrenceCounts(RandomAction.values);
  final faultCounts = OccurrenceCounts(NetworkFault.values);
  // A run that exceeds its time limit still reaches its tear-down.
  addTearDown(
    () => debugPrintSynchronously(
      [
        'Protocol of seed $seed:',
        ...protocol,
        'Actions of seed $seed: $actionCounts',
        'Faults of seed $seed: $faultCounts',
      ].join('\n'),
    ),
  );
  var position = 'the start of the run';
  try {
    final simulation = await SimulationBootstrap.start(environment);
    final devices = [
      await simulation.createDevice('device a'),
      await simulation.createDevice(
        'device b',
        clockOffset: const Duration(seconds: 4),
      ),
      await simulation.createDevice('device c'),
    ];
    final checks = RunChecks(simulation.book);
    for (final device in devices) {
      await device.synchronize();
      checks.checkStep(await observeDevice(device));
      await device.expectNoNotices();
    }
    final actions = DeviceActions(simulation);
    await actions.registerFirstList(devices.first);

    final generator = RandomStepGenerator(seed);
    final faultGenerator = RandomFaultGenerator(seed);
    for (var number = 1; number <= steps; number++) {
      position = 'step $number';
      final step = generator.next();
      final fault = pickFault(faultGenerator.next());
      await simulation.clock.advance(step.clockAdvance);
      final device = pickTarget(step.device, devices);
      final action = await actions.plan(device, step, fault);
      protocol.add(
        'step $number, +${step.clockAdvance.inMilliseconds} ms, '
        '${device.name}: ${action.description}'
        '${action.fault == null ? '' : ', fault ${action.fault!.name}'}',
      );
      actionCounts.add(action.kind);
      actionTotals.add(action.kind);
      final effective = await action.run();
      if (effective != null) {
        faultCounts.add(effective);
        faultTotals.add(effective);
      } else if (action.fault != null) {
        protocol.last += ' without effect';
      }
      checks.checkStep(await observeDevice(device));
      await device.expectNoNotices();
      simulation.guard.throwIfViolated();
    }

    position = 'the end of the run';
    await _expectConvergence(simulation, devices, checks);
  } on Object catch (error, stackTrace) {
    Error.throwWithStackTrace(
      TestFailure(
        describeFailure(
          seed: seed,
          position: position,
          error: error,
          protocol: protocol,
        ),
      ),
      stackTrace,
    );
  }
}

Future<void> _expectConvergence(
  SimulationBootstrap simulation,
  List<SimulatedDevice> devices,
  RunChecks checks,
) async {
  for (final device in devices) {
    device.isOffline = false;
    if (device.account == null) {
      await simulation.signIn(device);
      await device.synchronize();
    }
  }
  await simulation.clock.advance(
    deletionCommandHold(longerDeletionUndoDuration) +
        const Duration(seconds: 1),
  );
  // The first device only learns in the second pass what the others sent.
  for (var pass = 0; pass < 2; pass++) {
    for (final device in devices) {
      await device.synchronize();
    }
  }
  final fresh = await simulation.createDevice('fresh device');
  await fresh.synchronize();

  final expected = await readDeviceSnapshot(fresh.database);
  final differences = [
    for (final device in devices)
      ...describeDifferences(
        firstName: device.name,
        first: await readDeviceSnapshot(device.database),
        secondName: fresh.name,
        second: expected,
      ),
  ];
  if (differences.isNotEmpty) {
    fail(['The devices differ:', ...differences].join('\n'));
  }
  checks.checkEnd([
    for (final device in [...devices, fresh]) await observeDevice(device),
  ]);
  for (final device in [...devices, fresh]) {
    await device.expectNoNotices();
  }
  simulation.guard.throwIfViolated();
}

String describeFailure({
  required int seed,
  required String position,
  required Object error,
  required List<String> protocol,
}) => [
  'The run of seed $seed failed at $position:',
  '$error',
  'The last steps:',
  ...protocol.skip(max(0, protocol.length - _failureProtocolLength)),
].join('\n');
