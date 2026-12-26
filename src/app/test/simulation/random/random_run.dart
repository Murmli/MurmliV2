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
import 'device_actions.dart';
import 'disturbances/random_clock.dart';
import 'run_counts.dart';
import 'server_events/server_events.dart';

const _deviceNames = ['device a', 'device b', 'device c'];
const _failureProtocolLength = 20;

/// Lets three devices of a new user act at random and expects all of them to
/// end up equal to a fresh device. Adds what occurred to [totals], of the
/// faults only those that took effect.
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
    final actions = DeviceActions(simulation);
    final parts = (
      simulation: simulation,
      devices: devices,
      actions: actions,
      serverEvents: ServerEvents(
        environment: environment,
        clock: simulation.clock,
        book: simulation.book,
        subject: simulation.subject,
        labels: actions.noteLabels,
      ),
      protocol: protocol,
      counts: counts,
    );
    course = switch (mode) {
      SimulationMode.sequential => SequentialCourse(parts),
      SimulationMode.concurrent ||
      SimulationMode.overlapping => ConcurrentCourse(parts),
    };
    for (final device in devices) {
      await device.synchronize();
      await course.checkStart(device);
    }
    await actions.registerFirstList(devices.first);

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
    course?.countJumpEffects();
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
  course.checkEnd([
    for (final device in [...devices, fresh]) await observeDevice(device),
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
