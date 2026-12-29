import 'dart:collection';
import 'dart:io';

import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../device/simulated_device.dart';
import '../recording/sync_book.dart';
import 'accounts/fake_auth.dart';
import 'accounts/simulated_user.dart';
import 'api_instances.dart';
import 'loopback_guard.dart';
import 'routed_secure_storage.dart';
import 'sharing/invitation_secrets.dart';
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
  final _invitationSecrets = InvitationSecrets();

  final _users = <SimulatedUser>[];

  late final users = UnmodifiableListView(_users);

  SimulatedUser createUser(String name) {
    final user = SimulatedUser(name);
    _users.add(user);
    return user;
  }

  /// Has to run right after the server deleted the account of the [user]. The
  /// next sign-in creates another one, because the server refuses the deleted
  /// one.
  void replaceDeletedAccount(SimulatedUser user) {
    _auth.endSessionsOf(user.subject);
    user.replaceAccount();
  }

  Future<SimulatedDevice> createDevice(
    String name, {
    required SimulatedUser user,
    Duration clockOffset = Duration.zero,
  }) async {
    final device = SimulatedDevice(
      name: name,
      user: user,
      apiInstances: ApiInstances(_apiUrls),
      auth: _auth,
      clock: clock,
      clockOffset: clockOffset,
      guard: guard,
      book: book,
      invitationSecrets: _invitationSecrets,
    );
    await device.boot();
    addTearDown(device.close);
    await signIn(device);
    return device;
  }

  /// Signs a booted device in to the account of its user.
  Future<void> signIn(SimulatedDevice device) async {
    await device.signIn(device.user.email);
    await device.settle();
  }
}
