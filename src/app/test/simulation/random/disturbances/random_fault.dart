import 'dart:math';

import '../../../../tool/sync_simulation/arguments.dart';
import '../../environment/network_fault.dart';
import '../random_step.dart';

/// The raw values of the fault of one step.
typedef RandomFault = ({int fault, int target});

/// Draws both values for every step, used or not, so that the faults of a seed
/// depend neither on the state of the run nor on its length. It has a sequence
/// of its own, which leaves the steps of the seed as they are.
class RandomFaultGenerator {
  RandomFaultGenerator(int seed) : _random = Random(-seed);

  final Random _random;

  RandomFault next() =>
      (fault: _random.nextInt(rawValues), target: _random.nextInt(rawValues));
}

/// Without a second request at the same time an abandoned one would be the same
/// as a lost answer.
List<NetworkFault> faultsOf(SimulationMode mode) => [
  for (final fault in NetworkFault.values)
    if (mode != SimulationMode.sequential ||
        fault != NetworkFault.requestAbandoned)
      fault,
];

/// Null leaves the round undisturbed, which happens in half of the cases.
DrawnFault? pickFault(
  RandomFault drawn, {
  required List<NetworkFault> possible,
}) => drawn.fault.isEven
    ? null
    : (fault: pickTarget(drawn.fault ~/ 2, possible), target: drawn.target);
