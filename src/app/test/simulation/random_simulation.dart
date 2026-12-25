import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/sync_simulation/arguments.dart';
import '../../tool/sync_simulation/environment.dart';
import 'environment/simulation_clock.dart';
import 'environment/simulation_environment.dart';
import 'random/action_counts.dart';
import 'random/random_run.dart';

void main() {
  final environment = SimulationEnvironment.fromPlatform();
  final seeds = SeedRange.parse(requireVariable(seedsVariable));
  final steps = parseSteps(requireVariable(stepsVariable));
  late final serverTime = environment.readServerTime();
  final totals = ActionCounts();

  tearDownAll(() {
    final missing = totals.missing.map((action) => action.name);
    debugPrintSynchronously(
      'Actions of seeds $seeds: $totals; '
      'never: ${missing.isEmpty ? 'none' : missing.join(', ')}',
    );
  });

  for (final seed in seeds.numbers) {
    test(seedTestName(seed), () async {
      // Seeds that added up their time would pass the one hour the server
      // keeps its data.
      final start = await serverTime;
      await SimulationClock(environment, now: start).moveTo(start);
      await runRandomly(environment, seed: seed, steps: steps, totals: totals);
    }, timeout: Timeout(seedLimit(steps)));
  }
}
