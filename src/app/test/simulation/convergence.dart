import 'dart:io';

import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:app/app/core/identifiers/new_uuid.dart';
import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'device/simulated_device.dart';
import 'environment/fake_auth.dart';
import 'environment/routed_secure_storage.dart';
import 'environment/simulation_environment.dart';

Future<void> converge(SimulationEnvironment environment) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The binding answers every request with 400 otherwise.
  HttpOverrides.global = null;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());

  final endpoints = ProviderContainer.test(
    overrides: [flavorProvider.overrideWithValue(Flavor.local)],
  ).read(appEndpointsProvider);
  final device = SimulatedDevice(
    name: 'device a',
    apiTarget: environment.apiUrls.first,
    auth: FakeAuth(origin: endpoints.auth, issueToken: environment.issueToken),
  );
  await device.boot();
  addTearDown(device.close);

  // A new user per run, because the database of the environment outlives runs.
  await device.signIn('simulation-${newUuid()}@example.test');
  await device.settle();
  await device.completeRound();
  await device.settle();

  final scopes = await device.database.select(device.database.syncScopes).get();
  expect(scopes.where((scope) => scope.kind == 'personal'), hasLength(1));
  final lists = await device.database
      .select(device.database.shoppingLists)
      .get();
  // Only the server creates the default list, it has no name.
  expect(lists.map((list) => list.name), ['']);
  expect(
    device.crashReporter.calls.where((call) => call.startsWith('problem ')),
    isEmpty,
  );
}
