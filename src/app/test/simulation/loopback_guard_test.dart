import 'dart:async';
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
import 'checks/recorded_exchanges.dart';
import 'convergence.dart';
import 'device/device_snapshot.dart';
import 'device/simulated_device.dart';
import 'environment/loopback_guard.dart';
import 'environment/network_fault.dart';
import 'environment/routed_secure_storage.dart';
import 'environment/simulation_environment.dart';
import 'simulated_device_setup.dart';

// Reserved for documentation and never routed.
final _foreignApi = Uri.parse('http://192.0.2.1:5020');
final _emptySyncResponse = _syncResponse([]);

String _syncResponse(List<Json> results) => jsonEncode({
  'results': results,
  'scopes': <Object>[],
  'removedScopes': <Object>[],
  'coversAllScopes': true,
  'token': tokenOf(const {}),
  'hasMore': false,
  'serverTime': simulationStart.millisecondsSinceEpoch,
});

Uri _addressOf(HttpServer server) =>
    Uri.parse('http://${server.address.address}:${server.port}');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late List<String> receivedPaths;
  late List<List<Json>> receivedCommands;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
  });

  setUp(() {
    guard = LoopbackGuard();
    receivedPaths = [];
    receivedCommands = [];
    HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
    addTearDown(() => HttpOverrides.global = null);
  });

  Future<HttpServer> serveOnLoopback(
    FutureOr<String> Function(String path, String body) answer, {
    int syncStatus = 200,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final body = await utf8.decodeStream(request);
      receivedPaths.add(request.uri.path);
      if (request.uri.path == '/v1/sync') {
        request.response.statusCode = syncStatus;
      }
      request.response.headers
        ..contentType = ContentType.json
        ..set('answered-path', request.uri.path);
      request.response.write(await answer(request.uri.path, body));
      await request.response.close();
    });
    return server;
  }

  /// Applies every command, unless [syncResponse] is given.
  Future<SimulatedDevice> signedInDevice({
    String? syncResponse,
    int syncStatus = 200,
  }) async {
    final processedIds = <Object?>{};
    final api = await serveOnLoopback((path, body) {
      if (path != '/v1/sync') {
        return jsonEncode({'id': accountId});
      }
      final request = jsonDecode(body) as Json;
      final commands = (request['commands']! as List<Object?>).cast<Json>();
      receivedCommands.add(commands);
      return syncResponse ??
          _syncResponse([
            for (final command in commands)
              processedIds.add(command['id'])
                  ? resultOf(command, 'applied')
                  : repeatedResultOf(command, 'applied'),
          ]);
    }, syncStatus: syncStatus);
    final device = await bootDevice(guard: guard, apiUrls: [_addressOf(api)]);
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
      final device = await bootDevice(guard: guard, apiUrls: [_foreignApi]);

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
      (path, _) => jsonEncode(switch (path) {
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
    final server = await serveOnLoopback((_, _) => '{}');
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
    final before = await readLocalData(device.database);

    await device.attemptRoundOffline();

    expect(await readLocalData(device.database), before);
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
    expect(exchange.response, isNotNull);
  });

  test('the sync requests of a device alternate between the instances, others '
      'go to the first', () async {
    final pathsByInstance = <List<String>>[[], []];
    final instances = [
      for (final paths in pathsByInstance)
        await serveOnLoopback((path, _) {
          paths.add(path);
          return path == '/v1/sync'
              ? _emptySyncResponse
              : jsonEncode({'id': accountId});
        }),
    ];
    final device = await bootDevice(
      guard: guard,
      apiUrls: instances.map(_addressOf).toList(),
    );
    await device.signIn(signInEmail);

    for (var round = 0; round < 3; round++) {
      await device.synchronize();
    }

    expect(pathsByInstance, [
      ['/v1/users/me', '/v1/sync', '/v1/sync'],
      ['/v1/sync'],
    ]);
  });

  test('the app sees its cancel at once, while the exchange is still finished '
      'and recorded', () async {
    final arrival = Completer<void>();
    final answer = Completer<String>();
    final api = await serveOnLoopback((path, _) {
      if (path != '/v1/sync') {
        return jsonEncode({'id': accountId});
      }
      arrival.complete();
      return answer.future;
    });
    final device = await bootDevice(guard: guard, apiUrls: [_addressOf(api)]);
    await device.signIn(signInEmail);
    final cancelToken = CancelToken();
    final response = device.incarnation.run(
      () => device.incarnation.container
          .read(apiClientProvider)
          .post<String>(
            '/v1/sync',
            data: {'dataTypes': <Object>[], 'commands': <Object>[]},
            cancelToken: cancelToken,
          ),
    );
    await arrival.future;

    cancelToken.cancel();

    await expectLater(
      response,
      throwsA(isA<DioException>().having(CancelToken.isCancel, 'cancel', true)),
    );
    expect(device.book.openExchanges.countOf(device.name), 1);
    expect(device.book.exchanges, isEmpty);

    var isSettled = false;
    final settled = device.settle().then((_) => isSettled = true);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(isSettled, isFalse);

    answer.complete(_emptySyncResponse);
    await settled;

    expect(device.book.openExchanges.countOf(device.name), 0);
    final exchange = device.book.exchanges.single;
    expect(exchange.response, isNotNull);
    expect(exchange.isReceived, isFalse);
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

  group('a sync request with the fault', () {
    final commands = [
      for (final id in ['first', 'second', 'third'])
        listCommand(id, kind: 'create', listId: 'list of $id'),
    ];

    Future<Response<String>> postSync(
      SimulatedDevice device, {
      List<Json>? sent,
    }) => device.incarnation.run(
      () => device.incarnation.container
          .read(apiClientProvider)
          .post<String>(
            '/v1/sync',
            data: {'dataTypes': <Object>[], 'commands': sent ?? commands},
            options: Options(
              responseType: ResponseType.plain,
              validateStatus: (_) => true,
            ),
          ),
    );

    Iterable<Object?> idsOf(Iterable<Json> commands) =>
        commands.map((command) => command['id']);

    List<Json> resultsIn(Response<String> response) =>
        ((jsonDecode(response.data!) as Json)['results']! as List<Object?>)
            .cast<Json>();

    test('requestLost breaks the connection before the server sees '
        'it', () async {
      final device = await signedInDevice();
      device.armedFault.arm((fault: NetworkFault.requestLost, target: 0));

      await expectLater(postSync(device), failsWithoutConnection);

      expect(receivedCommands, isEmpty);
      expect(device.book.exchanges, isEmpty);
      expect(device.armedFault.finishRound(), NetworkFault.requestLost);
    });

    for (final (fault, statusCode, contentType, retryAfter) in [
      (NetworkFault.serverUnavailable, 502, 'text/html', null),
      (NetworkFault.foreignBadRequest, 400, 'text/html', null),
      (NetworkFault.retryAfter, 503, 'application/problem+json', '30'),
    ]) {
      test('${fault.name} is answered with $statusCode before the server sees '
          'it', () async {
        final device = await signedInDevice();
        device.armedFault.arm((fault: fault, target: 0));

        final response = await postSync(device);

        expect(response.statusCode, statusCode);
        expect(response.headers.value('content-type'), contentType);
        expect(response.headers.value('retry-after'), retryAfter);
        expect(receivedCommands, isEmpty);
        expect(device.book.exchanges, isEmpty);
        expect(device.armedFault.finishRound(), fault);
      });
    }

    void expectUnreceivedAnswer(SimulatedDevice device, NetworkFault fault) {
      expect(idsOf(receivedCommands.single), idsOf(commands));
      final exchange = device.book.exchanges.single;
      expect(exchange.isReceived, isFalse);
      expect(exchange.response!.results, hasLength(commands.length));
      expect(device.armedFault.finishRound(), fault);
    }

    test('answerLost breaks the connection after the server processed '
        'it', () async {
      final device = await signedInDevice();
      device.armedFault.arm((fault: NetworkFault.answerLost, target: 0));

      await expectLater(postSync(device), failsWithoutConnection);

      expectUnreceivedAnswer(device, NetworkFault.answerLost);
    });

    test('errorAfterProcessing hides the answer behind a 500', () async {
      const fault = NetworkFault.errorAfterProcessing;
      final device = await signedInDevice();
      device.armedFault.arm((fault: fault, target: 0));

      final response = await postSync(device);

      expect(response.statusCode, 500);
      expect(response.data, isEmpty);
      expectUnreceivedAnswer(device, fault);
    });

    test('answerTruncated delivers the first half of the answer', () async {
      const fault = NetworkFault.answerTruncated;
      final whole = _syncResponse([
        for (final command in commands) resultOf(command, 'applied'),
      ]);
      final device = await signedInDevice();
      device.armedFault.arm((fault: fault, target: 0));

      final response = await postSync(device);

      expect(response.statusCode, 200);
      expect(response.data, whole.substring(0, whole.length ~/ 2));
      expectUnreceivedAnswer(device, fault);
      expect(device.armedFault.truncatedAnswerCount, 1);
    });

    for (final (fault, status, seenIds, unseenId) in [
      (NetworkFault.commandFailed, 'failed', ['first'], 'second'),
      (NetworkFault.commandAccepted, 'accepted', ['first', 'second'], 'third'),
    ]) {
      test('${fault.name} keeps the command from the server and adds its '
          'result', () async {
        final device = await signedInDevice();
        device.armedFault.arm((fault: fault, target: 1));

        final response = await postSync(device);

        expect(idsOf(receivedCommands.single), seenIds);
        final exchange = device.book.exchanges.single;
        expect(exchange.isReceived, isTrue);
        expect(exchange.commands.map((command) => command.id), seenIds);
        expect(exchange.response!.results, hasLength(seenIds.length));
        expect(resultsIn(response), [
          for (final id in seenIds) {'commandId': id, 'status': 'applied'},
          {'commandId': unseenId, 'status': status},
        ]);
        expect(device.armedFault.finishRound(), fault);
      });

      test('${fault.name} leaves a request without commands '
          'undisturbed', () async {
        final device = await signedInDevice();
        device.armedFault.arm((fault: fault, target: 1));

        final response = await postSync(device, sent: []);

        expect(response.data, _emptySyncResponse);
        expect(device.book.exchanges.single.isReceived, isTrue);
        expect(device.armedFault.finishRound(), isNull);
      });
    }

    test('commandFailed hits the same command at most four times', () async {
      const fault = NetworkFault.commandFailed;
      final device = await signedInDevice();
      final effective = <NetworkFault?>[];

      for (var round = 0; round < 5; round++) {
        device.armedFault.arm((fault: fault, target: 0));
        await postSync(device);
        effective.add(device.armedFault.finishRound());
      }

      expect(effective, [fault, fault, fault, fault, null]);
      expect(idsOf(receivedCommands.last), idsOf(commands));
    });

    test('answerLost does not hide an error of the server', () async {
      final device = await signedInDevice(syncStatus: 500);
      device.armedFault.arm((fault: NetworkFault.answerLost, target: 0));

      await postSync(device);

      expect(
        guard.throwIfViolated,
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(contains(device.name), contains('500')),
          ),
        ),
      );
    });

    test('none meets another request, and a round without a sync request '
        'fails', () async {
      final device = await signedInDevice();
      device.armedFault.arm((fault: NetworkFault.requestLost, target: 0));

      await requestAccount(device);

      expect(
        device.armedFault.finishRound,
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(contains(device.name), contains('requestLost')),
          ),
        ),
      );
      expect((await postSync(device)).statusCode, 200);
    });

    for (final fault in NetworkFault.values) {
      test('${fault.name} ends the round as expected, and the next round sends '
          'what is still queued', () async {
        final device = await signedInDevice();
        await device.synchronize();
        await device.createList('Einkauf');
        await device.createList('Markt');

        expect(
          await device.synchronize(fault: (fault: fault, target: 0)),
          fault,
        );
        expect(device.ledger.openCommands, isNotEmpty);

        expect(await device.synchronize(), isNull);
        expect(device.ledger.openCommands, isEmpty);
        expect(
          device.reportedProblems,
          hasLength(device.armedFault.truncatedAnswerCount),
        );
      });
    }
  });
}
