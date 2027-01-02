import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/arguments.dart';
import '../checks/device_observation.dart';
import '../device/device_snapshot.dart';
import '../device/simulated_device.dart';
import '../environment/api_instances.dart';
import '../environment/simulation_bootstrap.dart';
import '../environment/simulation_environment.dart';
import 'courses/concurrent_course.dart';
import 'courses/drawn_step.dart';
import 'courses/run_course.dart';
import 'courses/sequential_course.dart';
import 'disturbances/random_clock.dart';
import 'parking/random_parking.dart';
import 'run_counts.dart';

const _deviceNamesByUser = {
  'user 1': ['device a', 'device b'],
  'user 2': ['device c', 'device d'],
  'user 3': ['device e'],
};
const _failureProtocolLength = 20;

/// Lets the devices of three new users act at random and expects those of each
/// user to end up equal to a fresh device of that user. Adds what occurred to
/// [totals], of the faults only those that took effect.
Future<void> runRandomly(
  SimulationEnvironment environment, {
  required SeedRun run,
  required int steps,
  required RunCounts totals,
}) async {
  final (:seed, :mode) = run;
  final protocol = <String>[];
  final counts = RunCounts(mode, total: totals);
  // A run that exceeds its time limit still reaches its tear-down.
  addTearDown(
    () => debugPrintSynchronously(
      [
        'Protocol of ${seedTestName(run)}:',
        ...protocol,
        ...counts.describe(seedTestName(run)),
      ].join('\n'),
    ),
  );
  RunCourse? course;
  try {
    final apiUrls = apiUrlsOfSeed(seed, environment.apiUrls);
    protocol.add(
      'start: the sync requests of each device '
      '${apiUrls.length == 1 ? 'use only the first API instance' : 'alternate between ${apiUrls.length} API instances'}',
    );
    final simulation = await SimulationBootstrap.start(
      environment,
      apiUrls: apiUrls,
    );
    final clockGenerator = RandomClockGenerator(
      seed,
      deviceCount: _deviceNamesByUser.values.expand((names) => names).length,
    );
    final devices = <SimulatedDevice>[];
    for (final MapEntry(key: userName, value: deviceNames)
        in _deviceNamesByUser.entries) {
      final user = simulation.createUser(userName);
      for (final name in deviceNames) {
        final offset = clockGenerator.startOffsets[devices.length];
        protocol.add('start, $name ($userName): clock ${offset.name}');
        counts.startOffsets.add(offset);
        devices.add(
          await simulation.createDevice(
            name,
            user: user,
            clockOffset: offset.duration,
          ),
        );
      }
    }
    final parts = (
      simulation: simulation,
      devices: devices,
      protocol: protocol,
      counts: counts,
    );
    final parking = drawParking(seed);
    course = switch (mode) {
      SimulationMode.sequential => SequentialCourse(parts, parking: parking),
      SimulationMode.concurrent ||
      SimulationMode.overlapping => ConcurrentCourse(parts, parking: parking),
    };
    for (final user in simulation.users) {
      await course.startAccount(user);
    }
    await course.takeSteps(
      drawSteps(seed, mode: mode, count: steps, clockGenerator: clockGenerator),
    );

    course.position = 'the end of the run';
    await _expectConvergence(simulation, devices, course);
  } on Object catch (error, stackTrace) {
    Error.throwWithStackTrace(
      TestFailure(
        describeFailure(
          run: run,
          position: course?.position ?? 'the start of the run',
          error: error,
          protocol: protocol,
        ),
      ),
      stackTrace,
    );
  } finally {
    course?.countEffects();
  }
}

Future<void> _expectConvergence(
  SimulationBootstrap simulation,
  List<SimulatedDevice> devices,
  RunCourse course,
) async {
  for (final device in devices) {
    device.isOffline = false;
    if (device.account == null) {
      await simulation.signIn(device);
      await device.synchronize();
    }
  }
  // In the first pass a device may learn that its account may write again, in the
  // second it sends the settings it kept to itself, in the third the others
  // learn them.
  for (var pass = 0; pass < 3; pass++) {
    for (final device in devices) {
      // A clock that was set back would keep its held commands for hours.
      await device.sendToBackground();
    }
  }
  final freshDevices = <SimulatedDevice>[];
  final differences = <String>[];
  for (final user in simulation.users) {
    final fresh = await simulation.createDevice(
      'fresh device of ${user.name}',
      user: user,
    );
    freshDevices.add(fresh);
    await fresh.synchronize();
    final expected = await readDeviceSnapshot(fresh.database);
    for (final device in devicesOf(user, devices)) {
      differences.addAll(
        describeDifferences(
          firstName: device.name,
          first: await readDeviceSnapshot(device.database),
          secondName: fresh.name,
          second: expected,
        ),
      );
    }
  }
  if (differences.isNotEmpty) {
    fail(['The devices differ:', ...differences].join('\n'));
  }
  course.checkEnd([
    for (final device in [...devices, ...freshDevices])
      await observeDevice(device),
  ]);
  simulation.guard.throwIfViolated();
}

String describeFailure({
  required SeedRun run,
  required String position,
  required Object error,
  required List<String> protocol,
}) => [
  'The run of ${seedTestName(run)} failed at $position:',
  '$error',
  'The last steps:',
  ...protocol.skip(max(0, protocol.length - _failureProtocolLength)),
].join('\n');
