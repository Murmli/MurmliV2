import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../checks/run_checks.dart';
import '../device/device_snapshot.dart';
import '../device/simulated_device.dart';
import '../environment/simulation_bootstrap.dart';
import '../environment/simulation_environment.dart';
import 'device_actions.dart';
import 'disturbances/random_clock.dart';
import 'disturbances/random_fault.dart';
import 'random_step.dart';
import 'run_counts.dart';

const _deviceNames = ['device a', 'device b', 'device c'];
const _failureProtocolLength = 20;

/// Lets three devices of a new user act at random and expects all of them to
/// end up equal to a fresh device. Adds what occurred to [totals], of the
/// faults only those that took effect.
Future<void> runRandomly(
  SimulationEnvironment environment, {
  required int seed,
  required int steps,
  required RunCounts totals,
}) async {
  final protocol = <String>[];
  final counts = RunCounts(total: totals);
  // A run that exceeds its time limit still reaches its tear-down.
  addTearDown(
    () => debugPrintSynchronously(
      [
        'Protocol of seed $seed:',
        ...protocol,
        ...counts.describe('seed $seed'),
      ].join('\n'),
    ),
  );
  var position = 'the start of the run';
  try {
    final simulation = await SimulationBootstrap.start(environment);
    final clockGenerator = RandomClockGenerator(
      seed,
      deviceCount: _deviceNames.length,
    );
    final devices = <SimulatedDevice>[];
    for (final (index, name) in _deviceNames.indexed) {
      final offset = clockGenerator.startOffsets[index];
      protocol.add('start, $name: clock ${offset.name}');
      counts.startOffsets.add(offset);
      devices.add(
        await simulation.createDevice(name, clockOffset: offset.duration),
      );
    }
    final checks = RunChecks(
      simulation.book,
      onRejection: counts.rejections.add,
    );
    for (final device in devices) {
      await device.synchronize();
      checks.checkStep(await observeDevice(device));
    }
    final actions = DeviceActions(simulation);
    await actions.registerFirstList(devices.first);

    final generator = RandomStepGenerator(seed);
    final faultGenerator = RandomFaultGenerator(seed);
    for (var number = 1; number <= steps; number++) {
      position = 'step $number';
      final step = generator.next();
      final fault = pickFault(faultGenerator.next());
      final drawnClockChange = clockGenerator.next();
      await simulation.clock.advance(step.clockAdvance);
      final device = pickTarget(step.device, devices);
      final clockChange = clockGenerator.changesClocks
          ? pickClockChange(drawnClockChange, current: device.clockOffset)
          : null;
      if (clockChange != null) {
        device.clockOffset = clockChange.duration;
        checks.noteClockChange(device.name);
        counts.clockChanges.add(clockChange);
      }
      final action = await actions.plan(device, step, fault);
      protocol.add(
        'step $number, +${step.clockAdvance.inMilliseconds} ms, '
        '${device.name}: '
        '${clockChange == null ? '' : 'clock set to ${clockChange.name}, '}'
        '${action.description}'
        '${action.fault == null ? '' : ', fault ${action.fault!.name}'}',
      );
      counts.actions.add(action.kind);
      final effective = await action.run();
      if (effective != null) {
        counts.faults.add(effective);
      } else if (action.fault != null) {
        protocol.last += ' without effect';
      }
      checks.checkStep(await observeDevice(device));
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
  // The first device only learns in the second pass what the others sent.
  for (var pass = 0; pass < 2; pass++) {
    for (final device in devices) {
      // A clock that was set back would keep its held commands for hours.
      await device.sendToBackground();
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
