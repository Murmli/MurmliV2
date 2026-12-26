import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/sync_simulation/arguments.dart';
import '../../tool/sync_simulation/environment.dart';
import 'environment/simulation_clock.dart';
import 'environment/simulation_environment.dart';
import 'random/random_run.dart';
import 'random/run_counts.dart';

void main() {
  final environment = SimulationEnvironment.fromPlatform();
  final seeds = SeedRange.parse(requireVariable(seedsVariable));
  final steps = parseSteps(requireVariable(stepsVariable));
  late final serverTime = environment.readServerTime();
  final modes = parseModes(requireVariable(modesVariable));
  final totals = {for (final mode in modes) mode: RunCounts(mode)};

  tearDownAll(
    () => debugPrintSynchronously(
      [
        for (final MapEntry(key: mode, value: counts) in totals.entries)
          ...counts.describe('seeds $seeds (${mode.name})'),
      ].join('\n'),
    ),
  );

  for (final run in seedRunsOf(seeds, modes)) {
    test(seedTestName(run), () async {
      // Seeds that added up their time would pass the one hour the server
      // keeps its data.
      final start = await serverTime;
      await SimulationClock(environment, now: start).moveTo(start);
      await runRandomly(
        environment,
        run: run,
        steps: steps,
        totals: totals[run.mode]!,
      );
    }, timeout: Timeout(seedLimit(steps)));
  }
}
