import 'package:flutter_test/flutter_test.dart';

import 'convergence.dart';
import 'environment/simulation_environment.dart';

void main() {
  test(
    'two devices of one user converge on the list one of them creates',
    () => converge(SimulationEnvironment.fromPlatform()),
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
