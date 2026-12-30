import 'package:flutter_test/flutter_test.dart';

import 'convergence.dart';
import 'environment/simulation_environment.dart';
import 'sharing_convergence.dart';

void main() {
  test(
    'two devices of one user and two users who share a list converge',
    () async {
      final environment = SimulationEnvironment.fromPlatform();
      await converge(environment);
      await convergeSharedLists(environment);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
