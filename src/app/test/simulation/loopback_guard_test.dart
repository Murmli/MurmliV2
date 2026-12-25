import 'dart:convert';
import 'dart:io';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/authentication/auth_client_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/authentication.dart';
import 'convergence.dart';
import 'device/device_snapshot.dart';
import 'device/simulated_device.dart';
import 'environment/loopback_guard.dart';
import 'environment/routed_secure_storage.dart';
import 'environment/simulation_environment.dart';
import 'simulated_device_setup.dart';

// Reserved for documentation and never routed.
final _foreignApi = Uri.parse('http://192.0.2.1:5020');
final _emptySyncResponse = jsonEncode({
  'results': <Object>[],
  'scopes': <Object>[],
  'removedScopes': <Object>[],
  'coversAllScopes': true,
  'token': 'sync-token',
  'hasMore': false,
  'serverTime': simulationStart.millisecondsSinceEpoch,
});

Uri _addressOf(HttpServer server) =>
    Uri.parse('http://${server.address.address}:${server.port}');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late List<String> receivedPaths;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
  });

  setUp(() {
    guard = LoopbackGuard();
    receivedPaths = [];
    HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
    addTearDown(() => HttpOverrides.global = null);
  });

  Future<HttpServer> serveOnLoopback(
    String Function(String path) answer,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      receivedPaths.add(request.uri.path);
      request.response.headers
        ..contentType = ContentType.json
        ..set('answered-path', request.uri.path);
      request.response.write(answer(request.uri.path));
      await request.response.close();
    });
    return server;
  }

  Future<SimulatedDevice> signedInDevice({String? syncResponse}) async {
    final api = await serveOnLoopback(
      (path) => path == '/v1/sync'
          ? syncResponse ?? _emptySyncResponse
          : jsonEncode({'id': accountId}),
    );
    final device = await bootDevice(guard: guard, apiTarget: _addressOf(api));
    await device.signIn(signInEmail);
    await device.settle();
    return device;
  }

  Future<Response<Object?>> requestAccount(SimulatedDevice device) =>
      device.incarnation.run(
        () => device.incarnation.container
            .read(apiClientProvider)
            .get<Object?>('/v1/users/me'),
      );

  Future<Response<Object?>> requestSession(SimulatedDevice device) =>
      device.incarnation.run(
        () => device.incarnation.container
            .read(authClientProvider)
            .post<Object?>(emailSignInPath, data: {'email': signInEmail}),
      );

  final failsWithoutConnection = throwsA(
    isA<DioException>().having(
      (exception) => exception.type,
      'type',
      DioExceptionType.connectionError,
    ),
  );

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
      final device = await bootDevice(guard: guard, apiTarget: _foreignApi);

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
    final control = await serveOnLoopback(
      (path) => jsonEncode(switch (path) {
        '/tokens' => {'token': jsonWebTokenIssuedAt(simulationStart)},
        _ => {'serverTime': simulationStart.millisecondsSinceEpoch},
      }),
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
    final server = await serveOnLoopback((path) => '{}');
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    final request = await client.getUrl(_addressOf(server));
    final response = await request.close();
    await response.drain<void>();

    expect(response.statusCode, 200);
    expect(guard.violations, isEmpty);
  });

  test('an offline device reaches neither the API nor auth until it is back '
      'online', () async {
    final device = await signedInDevice();
    receivedPaths.clear();
    device.isOffline = true;

    await expectLater(requestAccount(device), failsWithoutConnection);
    await expectLater(requestSession(device), failsWithoutConnection);
    expect(receivedPaths, isEmpty);
    expect(guard.violations, isEmpty);

    device.isOffline = false;
    expect((await requestAccount(device)).data, {'id': accountId});
    expect((await requestSession(device)).statusCode, 200);
    expect(receivedPaths, ['/v1/users/me']);
  });

  test(
    'an offline device still reports requests to a foreign address',
    () async {
      final device = await bootDevice(guard: guard);
      device.isOffline = true;
      final foreignPath = _foreignApi.replace(path: '/v1/users/me');

      for (final provider in [apiClientProvider, authClientProvider]) {
        await expectLater(
          device.incarnation.run(
            () => device.incarnation.container
                .read(provider)
                .getUri<void>(foreignPath),
          ),
          throwsA(isA<DioException>()),
        );
      }

      expect(guard.violations, [foreignPath, foreignPath]);
    },
  );

  test('a round without network fails and leaves the database '
      'unchanged', () async {
    final device = await signedInDevice();
    await device.completeRound();
    await device.settle();
    device.isOffline = true;
    await device.createList('Einkauf');
    Future<List<Object?>> readDatabase() async => [
      await readDeviceSnapshot(device.database),
      await device.database.select(device.database.syncCommands).get(),
      await device.database.select(device.database.syncStates).get(),
      await device.database.select(device.database.syncNotices).get(),
    ];
    final before = await readDatabase();

    await device.attemptRoundOffline();

    expect(await readDatabase(), before);
    expect(device.book.exchanges, hasLength(1));
  });

  test('a device signed out without network ends its queued commands and signs '
      'in again', () async {
    final device = await signedInDevice();
    await device.completeRound();
    await device.settle();
    device.isOffline = true;
    await device.createList('Einkauf');
    expect(device.ledger.openCommands, isNotEmpty);

    await device.signOut();

    expect(device.account, isNull);
    expect(device.ledger.openCommands, isEmpty);

    device.isOffline = false;
    await device.signIn(signInEmail);
    await device.completeRound();
    await device.settle();

    expect(device.account?.id, accountId);
    expect(device.book.exchanges, hasLength(2));
  });

  test('the app receives a sync response unchanged and only the sync exchange '
      'is recorded', () async {
    final device = await signedInDevice();
    await requestAccount(device);

    final response = await device.incarnation.run(
      () => device.incarnation.container
          .read(apiClientProvider)
          .post<String>(
            '/v1/sync',
            data: {'dataTypes': <Object>[], 'commands': <Object>[]},
            options: Options(responseType: ResponseType.plain),
          ),
    );

    expect(response.statusCode, 200);
    expect(response.statusMessage, 'OK');
    expect(response.headers.value('answered-path'), '/v1/sync');
    expect(response.data, _emptySyncResponse);
    final exchange = device.book.exchanges.single;
    expect(exchange.deviceName, device.name);
    expect(exchange.statusCode, 200);
    expect(exchange.response?.coversAllScopes, isTrue);
  });

  test(
    'an unreadable sync response fails the run without quoting it',
    () async {
      const unreadable = '{"token": "secret-token", ';
      final device = await signedInDevice(syncResponse: unreadable);

      await expectLater(
        device.completeRound(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(
              contains(device.name),
              contains('200'),
              isNot(contains('secret-token')),
            ),
          ),
        ),
      );
    },
  );
}
