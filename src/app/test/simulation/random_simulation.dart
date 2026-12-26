import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/sync_simulation/arguments.dart';
import '../../tool/sync_simulation/environment.dart';
import 'environment/network_fault.dart';
import 'environment/simulation_clock.dart';
import 'environment/simulation_environment.dart';
import 'random/occurrence_counts.dart';
import 'random/random_run.dart';
import 'random/random_step.dart';

void main() {
  final environment = SimulationEnvironment.fromPlatform();
  final seeds = SeedRange.parse(requireVariable(seedsVariable));
  final steps = parseSteps(requireVariable(stepsVariable));
  late final serverTime = environment.readServerTime();
  final actionTotals = OccurrenceCounts(RandomAction.values);
  final faultTotals = OccurrenceCounts(NetworkFault.values);

  tearDownAll(
    () => debugPrintSynchronously(
      'Actions of seeds $seeds: ${actionTotals.describeWithMissing()}\n'
      'Faults of seeds $seeds: ${faultTotals.describeWithMissing()}',
    ),
  );

  for (final seed in seeds.numbers) {
    test(seedTestName(seed), () async {
      // Seeds that added up their time would pass the one hour the server
      // keeps its data.
      final start = await serverTime;
      await SimulationClock(environment, now: start).moveTo(start);
      await runRandomly(
        environment,
        seed: seed,
        steps: steps,
        actionTotals: actionTotals,
        faultTotals: faultTotals,
      );
    }, timeout: Timeout(seedLimit(steps)));
  }
}
