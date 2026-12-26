import 'dart:io';

import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:app/app/core/identifiers/new_uuid.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../device/simulated_device.dart';
import '../recording/sync_book.dart';
import 'api_instances.dart';
import 'fake_auth.dart';
import 'loopback_guard.dart';
import 'routed_secure_storage.dart';
import 'simulation_clock.dart';
import 'simulation_environment.dart';

/// What the devices of one run share.
class SimulationBootstrap {
  SimulationBootstrap._({
    required this.environment,
    required this._apiUrls,
    required this._auth,
    required this.clock,
    required this.guard,
  });

  static Future<SimulationBootstrap> start(
    SimulationEnvironment environment, {
    required List<Uri> apiUrls,
  }) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final guard = LoopbackGuard();
    // Also replaces the override of the binding, which answers 400 to
    // everything.
    HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());

    final endpoints = ProviderContainer.test(
      overrides: [flavorProvider.overrideWithValue(Flavor.local)],
    ).read(appEndpointsProvider);
    return SimulationBootstrap._(
      environment: environment,
      apiUrls: apiUrls,
      auth: FakeAuth(
        origin: endpoints.auth,
        issueToken: environment.issueToken,
        guard: guard,
      ),
      clock: SimulationClock(
        environment,
        now: await environment.readServerTime(),
      ),
      guard: guard,
    );
  }

  final SimulationEnvironment environment;
  final List<Uri> _apiUrls;
  final FakeAuth _auth;
  final SimulationClock clock;
  final LoopbackGuard guard;
  final book = SyncBook();

  // A new user per run, because the database of the environment outlives runs.
  var _email = _newEmail();

  static String _newEmail() => 'simulation-${newUuid()}@example.test';

  /// What the server knows the user by.
  String get subject => _email.split('@').first;

  /// Has to run right after the server deleted the user. The next sign-in
  /// creates another one, because the server refuses the deleted one.
  void replaceDeletedAccount() {
    _auth.endSessionsOf(subject);
    _email = _newEmail();
  }

  /// Boots a device and signs it in to the user of the run.
  Future<SimulatedDevice> createDevice(
    String name, {
    Duration clockOffset = Duration.zero,
  }) async {
    final device = SimulatedDevice(
      name: name,
      apiInstances: ApiInstances(_apiUrls),
      auth: _auth,
      clock: clock,
      clockOffset: clockOffset,
      guard: guard,
      book: book,
    );
    await device.boot();
    addTearDown(device.close);
    await signIn(device);
    return device;
  }

  /// Signs a booted device in to the user of the run.
  Future<void> signIn(SimulatedDevice device) async {
    await device.signIn(_email);
    await device.settle();
  }
}
