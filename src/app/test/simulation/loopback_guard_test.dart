import 'dart:convert';
import 'dart:io';

import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../helpers/authentication.dart';
import 'convergence.dart';
import 'device/simulated_device.dart';
import 'environment/fake_auth.dart';
import 'environment/loopback_guard.dart';
import 'environment/routed_secure_storage.dart';
import 'environment/simulation_clock.dart';
import 'environment/simulation_environment.dart';

// Reserved for documentation and never routed.
final _foreignApi = Uri.parse('http://192.0.2.1:5020');
final _serverTime = DateTime.utc(2026);

Future<HttpServer> _serveOnLoopback(Object Function(String path) answer) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    await request.drain<void>();
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(answer(request.uri.path)));
    await request.response.close();
  });
  return server;
}

Uri _addressOf(HttpServer server) =>
    Uri.parse('http://${server.address.address}:${server.port}');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
  });

  setUp(() {
    guard = LoopbackGuard();
    HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
    addTearDown(() => HttpOverrides.global = null);
  });

  Matcher namesForeignAddress() => throwsA(
    isA<TestFailure>().having(
      (failure) => failure.message,
      'message',
      allOf(
        contains('tried to reach an address outside this machine'),
        contains('192.0.2.1'),
      ),
    ),
  );

  test(
    'a refusal the app treats as a failed request is still recorded',
    () async {
      final endpoints = ProviderContainer.test(
        overrides: [flavorProvider.overrideWithValue(Flavor.local)],
      ).read(appEndpointsProvider);
      final device = SimulatedDevice(
        name: 'device a',
        apiTarget: _foreignApi,
        auth: FakeAuth(
          origin: endpoints.auth,
          issueToken: (subject) async => jsonWebTokenIssuedAt(_serverTime),
          guard: guard,
        ),
        clock: SimulationClock(
          SimulationEnvironment(
            apiUrls: [_foreignApi],
            controlUrl: _foreignApi,
          ),
          now: _serverTime,
        ),
        clockOffset: Duration.zero,
        guard: guard,
      );
      await device.boot();
      addTearDown(device.close);

      final result = await device.incarnation.run(
        () => device.incarnation.container
            .read(signedInAccountProvider.notifier)
            .signInWithEmail(email: signInEmail, password: signInPassword),
      );

      expect(result, SignInResult.apiRequestFailed);
      expect(guard.violations, [_foreignApi.replace(path: '/v1/users/me')]);
      expect(guard.throwIfViolated, namesForeignAddress());
    },
  );

  test('a run against a foreign address aborts and names it', () async {
    final control = await _serveOnLoopback(
      (path) => switch (path) {
        '/tokens' => {'token': jsonWebTokenIssuedAt(_serverTime)},
        _ => {'serverTime': _serverTime.millisecondsSinceEpoch},
      },
    );

    await expectLater(
      converge(
        SimulationEnvironment(
          apiUrls: [_foreignApi],
          controlUrl: _addressOf(control),
        ),
      ),
      namesForeignAddress(),
    );
  });

  test(
    'a plain request to a foreign address is refused and recorded',
    () async {
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      await expectLater(
        () async => client.getUrl(Uri.parse('http://192.0.2.1/?secret=value')),
        throwsStateError,
      );

      expect(guard.violations, [Uri.parse('http://192.0.2.1/')]);
    },
  );

  test('a plain request to this machine passes and records nothing', () async {
    final server = await _serveOnLoopback((path) => const <String, Object>{});
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    final request = await client.getUrl(_addressOf(server));
    final response = await request.close();
    await response.drain<void>();

    expect(response.statusCode, 200);
    expect(guard.violations, isEmpty);
  });
}
