import 'package:flutter_test/flutter_test.dart';

import 'convergence.dart';
import 'environment/simulation_environment.dart';

void main() {
  test(
    'a device that signs in receives the data of the server',
    () => converge(SimulationEnvironment.fromPlatform()),
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
