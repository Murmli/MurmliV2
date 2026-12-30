import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/authentication.dart';
import '../checks/device_observation.dart';
import '../checks/recorded_exchanges.dart';
import '../checks/rules/problem_rule.dart';
import '../environment/api_instances.dart';
import '../environment/loopback_guard.dart';
import '../environment/network/redirecting_api_adapter.dart';
import '../environment/network_fault.dart';
import '../environment/request_hold.dart';
import '../environment/sharing/invitation_secrets.dart';
import '../environment/sharing/sharing_gate.dart';
import '../random/sharing/operation_queue.dart';
import '../recording/open_exchanges.dart';
import '../recording/sync_book.dart';
import '../simulated_device_setup.dart';
import 'simulated_device.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late CommandServer server;

  setUpAll(prepareDevicePlatform);

  setUp(() {
    guard = installLoopbackGuard();
    server = CommandServer();
  });

  /// A device after its first sync, whose list still waits to be sent.
  Future<SimulatedDevice> deviceWithQueuedList({
    FutureOr<String> Function(String body)? answerSync,
    int Function()? readSyncStatus,
  }) async {
    final api = await serveOnLoopback(
      (path, body) => path == '/v1/sync'
          ? (answerSync ?? server.process)(body)
          : jsonEncode({'id': accountId}),
      readSyncStatus: readSyncStatus,
    );
    final device = await bootDevice(guard: guard, apiUrls: [addressOf(api)]);
    await device.signIn(signInEmail);
    await device.synchronize();
    await device.createList('Einkauf');
    server.receivedCommands.clear();
    return device;
  }

  List<int> sentCommandCounts() => [
    for (final commands in server.receivedCommands) commands.length,
  ];

  Future<void> expectNoUnexpectedProblem(SimulatedDevice device) async =>
      expect(checkProblems(await observeDevice(device)), isEmpty);

  for (final point in HoldPoint.values) {
    group('a round held ${point.name}', () {
      final countWhileHeld = point == HoldPoint.beforeSending ? 0 : 1;

      test('leaves a change made meanwhile to the next round', () async {
        final device = await deviceWithQueuedList();

        await device.holdRound(
          point,
          step: device.synchronize,
          meanwhile: () async {
            expect(server.receivedCommands, hasLength(countWhileHeld));
            await device.createList('Markt');
            expect(device.ledger.openCommands, hasLength(2));
          },
        );

        expect(sentCommandCounts(), [1, 1]);
        expect(device.ledger.openCommands, isEmpty);
      });

      test('lets the operations of others run and its own follow', () async {
        final device = await deviceWithQueuedList();
        final other = await deviceWithQueuedList();
        final operations = OperationQueue();
        final finished = <String>[];

        await device.holdRound(
          point,
          step: device.synchronize,
          meanwhile: () async {
            expect(
              () => operations.run(device, () async {}),
              throwsA(isA<TestFailure>()),
            );
            await operations.run(other, () async => finished.add('other'));
          },
        );
        await operations.run(device, () async => finished.add('own'));

        expect(finished, ['other', 'own']);
      });

      test('with a fault may leave a change made meanwhile', () async {
        final device = await deviceWithQueuedList();
        const fault = NetworkFault.answerLost;
        NetworkFault? effective;

        await device.holdRound(
          point,
          step: () async => effective = await device.synchronize(
            fault: (fault: fault, target: 0),
          ),
          meanwhile: () => device.createList('Markt'),
        );

        expect(effective, fault);
        expect(device.ledger.openCommands, hasLength(2));
      });

      test('is followed by one round with the fault of the second '
          'call', () async {
        final device = await deviceWithQueuedList();
        const fault = NetworkFault.answerLost;
        NetworkFault? firstEffective;
        NetworkFault? secondEffective;

        await device.holdRound(
          point,
          step: () async => firstEffective = await device.synchronize(),
          meanwhile: () async => secondEffective = await device.synchronize(
            fault: (fault: fault, target: 0),
          ),
        );

        expect(firstEffective, isNull);
        expect(secondEffective, fault);
        expect(sentCommandCounts(), [1, 0]);
        expect(
          [
            for (final exchange in device.book.exchanges.skip(1))
              exchange.isReceived,
          ],
          [true, false],
        );
      });

      test('is dropped after the token was discarded, and the follow-up '
          'fetches the full state', () async {
        final device = await deviceWithQueuedList();
        const fault = NetworkFault.answerLost;
        NetworkFault? firstEffective;
        NetworkFault? secondEffective;

        await device.holdRound(
          point,
          step: () async => firstEffective = await device.synchronize(),
          meanwhile: () async => secondEffective = await device
              .requestFullState(fault: (fault: fault, target: 0)),
        );

        expect(firstEffective, isNull);
        expect(secondEffective, fault);
        expect(sentCommandCounts(), [1, 1]);
        expect(
          [
            for (final exchange in device.book.exchanges.skip(1))
              (hasToken: exchange.hasToken, isReceived: exchange.isReceived),
          ],
          [
            (hasToken: true, isReceived: false),
            (hasToken: false, isReceived: false),
          ],
        );
        expect(device.ledger.openCommands, hasLength(1));

        await device.synchronize();

        expect(device.ledger.openCommands, isEmpty);
        await expectNoUnexpectedProblem(device);
      });

      test('ends with a sign-out and leaves nothing behind', () async {
        final device = await deviceWithQueuedList();

        await device.holdRound(
          point,
          step: () => device.synchronize(
            fault: (fault: NetworkFault.answerTruncated, target: 0),
          ),
          meanwhile: device.signOut,
        );

        expect(device.account, isNull);
        expect(device.ledger.openCommands, isEmpty);
        expect(sentCommandCounts(), [1]);
        expect(device.book.exchanges.last.isReceived, isFalse);
        expect(device.armedFault.truncatedAnswerCount, 0);
        await expectNoUnexpectedProblem(device);
      });

      test('ends with a restart, after which the change is sent '
          'again', () async {
        final device = await deviceWithQueuedList();
        final killed = device.incarnation;

        await device.holdRound(
          point,
          step: device.synchronize,
          meanwhile: device.restart,
        );

        expect(device.incarnation, isNot(same(killed)));
        expect(sentCommandCounts(), [1]);
        expect(device.book.exchanges.last.isReceived, isFalse);
        expect(device.ledger.openCommands, hasLength(1));

        await device.synchronize();

        expect(sentCommandCounts(), [1, 1]);
        expect(device.ledger.openCommands, isEmpty);
        await expectNoUnexpectedProblem(device);
      });

      for (final (description, fault, end)
          in <(String, NetworkFault?, Future<void> Function(SimulatedDevice))>[
            ('a sign-out', null, (device) => device.signOut()),
            ('a restart', null, (device) => device.restart()),
            (
              'a sign-out with another fault',
              NetworkFault.commandFailed,
              (device) => device.signOut(),
            ),
          ]) {
        test('that ends with $description does not hide an error of the '
            'server', () async {
          var syncStatus = 200;
          final device = await deviceWithQueuedList(
            readSyncStatus: () => syncStatus,
          );
          syncStatus = 500;

          await expectLater(
            device.holdRound(
              point,
              step: () => device.synchronize(
                fault: fault == null ? null : (fault: fault, target: 0),
              ),
              meanwhile: () => end(device),
            ),
            throwsA(
              isA<StateError>().having(
                (error) => error.message,
                'message',
                allOf(contains(device.name), contains('500')),
              ),
            ),
          );
        });
      }
    });
  }

  test('a round ends in the book once the server has answered, however late '
      'the app learns of it', () async {
    final device = await deviceWithQueuedList();
    late final int heldTick;

    await device.holdRound(
      HoldPoint.beforeDelivery,
      step: device.synchronize,
      meanwhile: () async => heldTick = device.book.takeTick(),
    );

    expect(device.book.exchanges.last.span.end, lessThan(heldTick));
  });

  /// Writes past the app, like an answer that is applied although it must not.
  Future<void> insertLateList(AppDatabase database) => database
      .into(database.shoppingLists)
      .insert(ShoppingListsCompanion.insert(id: 'late list', name: 'Spät'));

  Matcher failsNaming(String text) => throwsA(
    isA<TestFailure>().having(
      (failure) => failure.message,
      'message',
      allOf(contains('device a'), contains(text)),
    ),
  );

  test('a faulty held round that changes local data fails', () async {
    final device = await deviceWithQueuedList();

    await expectLater(
      device.holdRound(
        HoldPoint.beforeSending,
        step: () => device.synchronize(
          fault: (fault: NetworkFault.requestLost, target: 0),
        ),
        meanwhile: () async {
          await device.createList('Markt');
          // Runs once the release has begun to read the local data.
          unawaited(Future(() => insertLateList(device.database)));
        },
      ),
      failsNaming('changed local data'),
    );
  });

  test('a killed process that changes local data fails', () async {
    final device = await deviceWithQueuedList();

    await expectLater(
      device.holdRound(
        HoldPoint.beforeDelivery,
        step: device.synchronize,
        meanwhile: () =>
            Future.wait([device.restart(), insertLateList(device.database)]),
      ),
      failsNaming('the killed process changed local data'),
    );
  });

  test('a cancelled round that leaves data after the sign-out fails', () async {
    final device = await deviceWithQueuedList();

    await expectLater(
      device.holdRound(
        HoldPoint.beforeDelivery,
        step: () async {
          await device.synchronize();
          await insertLateList(device.database);
        },
        meanwhile: device.signOut,
      ),
      failsNaming('after the sign-out'),
    );
  });

  for (final (trace, leaveTrace)
      in <(String, Future<void> Function(AppDatabase))>[
        (
          'the next request carries a token',
          (database) => database
              .update(database.syncStates)
              .write(const SyncStatesCompanion(token: Value('outdated token'))),
        ),
        ('late list', insertLateList),
      ]) {
    test('an outdated answer that leaves a trace fails: $trace', () async {
      late final SimulatedDevice device;
      var requestCount = 0;
      device = await deviceWithQueuedList(
        answerSync: (body) async {
          // The first request is the first sync, the second the held one.
          if (++requestCount == 2) {
            await leaveTrace(device.database);
          }
          return server.process(body);
        },
      );

      await expectLater(
        device.holdRound(
          HoldPoint.beforeSending,
          step: device.synchronize,
          meanwhile: device.requestFullState,
        ),
        throwsA(
          isA<TestFailure>().having(
            (failure) => failure.message,
            'message',
            allOf(
              contains('device a'),
              contains('an answer from before the discarded token'),
              contains(trace),
            ),
          ),
        ),
      );
    });
  }

  test('a follow-up without all scopes fails after the token was '
      'discarded', () async {
    var requestCount = 0;
    final device = await deviceWithQueuedList(
      answerSync: (body) {
        final answer = jsonDecode(server.process(body)) as Json;
        // The first request is the first sync, the second the held one.
        return jsonEncode({...answer, 'coversAllScopes': ++requestCount != 3});
      },
    );

    await expectLater(
      device.holdRound(
        HoldPoint.beforeSending,
        step: device.synchronize,
        meanwhile: device.requestFullState,
      ),
      failsNaming('does not cover all scopes'),
    );
  });

  test('a request waits only after its body was read', () async {
    final body = StreamController<Uint8List>();
    final gate = RequestGate();
    final armedFault = ArmedFault(deviceName: 'device a')
      ..arm((fault: NetworkFault.requestLost, target: 0));
    final adapter = RedirectingApiAdapter(
      origin: unusedAddress,
      apiInstances: ApiInstances([unusedAddress]),
      guard: guard,
      deviceName: 'device a',
      userName: defaultUserName,
      isOffline: () => false,
      readClock: () => simulationStart,
      book: SyncBook(),
      armedFault: armedFault,
      gate: gate,
      sharingGate: SharingGate(),
      invitationSecrets: InvitationSecrets(),
      observeQueue: () async {},
      readServerTime: () => simulationStart,
      readWaitingCommandIds: (_) async => const {},
    );
    final hold = gate.holdNext(HoldPoint.beforeSending);
    final answer = adapter.fetch(
      RequestOptions(
        baseUrl: '$unusedAddress',
        path: '/v1/sync',
        data: <String, Object?>{},
      ),
      body.stream,
      null,
    );

    await pumpEventQueue();
    expect(hold.isReached, isFalse);

    await body.close();
    await hold.reached;
    hold.release();
    await expectLater(answer, throwsA(isA<DioException>()));
  });

  test('a request released right before its killed process closes the '
      'connections reaches the server and the book', () async {
    final device = await deviceWithQueuedList();
    final previousExchangeCount = device.book.exchanges.length;
    final hold = device.requestGate.holdNext(HoldPoint.beforeSending);
    final response = device.incarnation.run(
      () => device.incarnation.container
          .read(apiClientProvider)
          .post<String>(
            '/v1/sync',
            data: {'dataTypes': <Object>[], 'commands': <Object>[]},
            options: Options(responseType: ResponseType.plain),
          ),
    );
    await hold.reached;

    device.incarnation.cutOff();
    hold.release();
    device.incarnation.dispose();

    await expectLater(response, throwsA(isA<DioException>()));
    await device.boot();
    await device.settle();
    expect(sentCommandCounts(), [0]);
    final exchange = device.book.exchanges.skip(previousExchangeCount).single;
    expect(exchange.isReceived, isFalse);
  });

  test('a request during the held round fails the second round', () async {
    final device = await deviceWithQueuedList();

    await expectLater(
      device.holdRound(
        HoldPoint.beforeSending,
        step: device.synchronize,
        meanwhile: () async {
          await device.incarnation.run(
            () => device.incarnation.container
                .read(apiClientProvider)
                .post<String>(
                  '/v1/sync',
                  data: {'dataTypes': <Object>[], 'commands': <Object>[]},
                  options: Options(responseType: ResponseType.plain),
                ),
          );
          await device.synchronize();
        },
      ),
      failsNaming('during the first one'),
    );
  });

  for (final isFirstProcessedFirst in [true, false]) {
    test('an abandoned request overlaps the next round, processed first: '
        '$isFirstProcessedFirst', () async {
      var requestCount = 0;
      final secondAnswered = Completer<void>();
      final device = await deviceWithQueuedList(
        answerSync: (body) async {
          // The first request is the first sync.
          switch (++requestCount) {
            case 2 when isFirstProcessedFirst:
              final answer = server.process(body);
              await secondAnswered.future;
              return answer;
            case 2:
              await secondAnswered.future;
              return server.process(body);
            case 3:
              secondAnswered.complete();
          }
          return server.process(body);
        },
      );
      device.book.openExchanges.takeRequestOverlaps();

      expect(
        await device.synchronize(
          fault: (fault: NetworkFault.requestAbandoned, target: 0),
        ),
        NetworkFault.requestAbandoned,
      );

      expect(device.ledger.openCommands, isEmpty);
      expect(device.book.openExchanges.takeRequestOverlaps(), [
        RequestOverlap.separate,
        RequestOverlap.overlapping,
      ]);
      final exchanges = device.book.exchanges.skip(1);
      expect(
        exchanges.map((exchange) => exchange.isReceived),
        unorderedEquals([true, false]),
      );
      for (final exchange in exchanges) {
        expect(
          exchange.response!.results.single.status,
          SyncResultStatus.applied,
        );
      }
    });
  }

  test('the gate is idle only after the held request ended', () async {
    final gate = RequestGate();
    final hold = gate.holdNext(HoldPoint.beforeSending);
    final request = gate.pass(
      (hold) => hold!.waitAt(HoldPoint.beforeSending),
      carriesToken: false,
    );
    var isIdle = false;
    final idle = gate.untilIdle().then((_) => isIdle = true);

    await pumpEventQueue();
    expect(isIdle, isFalse);

    hold.release();
    await request;
    await idle;
    expect(isIdle, isTrue);
  });

  test('a late answer changes neither its round nor the next fault', () async {
    final armedFault = ArmedFault(deviceName: 'device a');
    const drawn = (fault: NetworkFault.answerTruncated, target: 0);
    final first = armedFault.arm(drawn);
    final late = armedFault.take()!;
    expect(first.finish(), isNull);
    final second = armedFault.arm(drawn);

    late.confirm();

    expect(armedFault.truncatedAnswerCount, 0);
    expect(armedFault.take(), same(second));
    expect(second.finish(), isNull);
  });
}
