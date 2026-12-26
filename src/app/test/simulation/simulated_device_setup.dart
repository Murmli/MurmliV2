import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../helpers/authentication.dart';
import 'device/simulated_device.dart';
import 'environment/api_instances.dart';
import 'environment/fake_auth.dart';
import 'environment/loopback_guard.dart';
import 'environment/simulation_clock.dart';
import 'environment/simulation_environment.dart';
import 'recording/sync_book.dart';

final unusedAddress = Uri.parse('http://127.0.0.1:1');
final simulationStart = DateTime.utc(2026);

SimulationClock clockControlledAt(Uri controlUrl) => SimulationClock(
  SimulationEnvironment(apiUrls: [unusedAddress], controlUrl: controlUrl),
  now: simulationStart,
);

Future<SimulatedDevice> bootDevice({
  required LoopbackGuard guard,
  String name = 'device a',
  List<Uri>? apiUrls,
  SimulationClock? clock,
  Duration clockOffset = Duration.zero,
}) async {
  final endpoints = ProviderContainer.test(
    overrides: [flavorProvider.overrideWithValue(Flavor.local)],
  ).read(appEndpointsProvider);
  final device = SimulatedDevice(
    name: name,
    apiInstances: ApiInstances(apiUrls ?? [unusedAddress]),
    auth: FakeAuth(
      origin: endpoints.auth,
      issueToken: (subject) async => jsonWebTokenIssuedAt(simulationStart),
      guard: guard,
    ),
    clock: clock ?? clockControlledAt(unusedAddress),
    clockOffset: clockOffset,
    guard: guard,
    book: SyncBook(),
  );
  await device.boot();
  addTearDown(device.close);
  return device;
}
