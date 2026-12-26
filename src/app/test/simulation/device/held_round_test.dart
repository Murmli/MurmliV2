import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/authentication.dart';
import '../checks/device_observation.dart';
import '../checks/rules/problem_rule.dart';
import '../environment/loopback_guard.dart';
import '../environment/network_fault.dart';
import '../environment/request_hold.dart';
import '../environment/routed_secure_storage.dart';
import '../recording/open_exchanges.dart';
import '../simulated_device_setup.dart';
import 'simulated_device.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late CommandServer server;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
  });

  setUp(() {
    guard = LoopbackGuard();
    server = CommandServer();
    HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
    addTearDown(() => HttpOverrides.global = null);
  });

  /// A device after its first sync, whose list still waits to be sent.
  Future<SimulatedDevice> deviceWithQueuedList({
    FutureOr<String> Function(String body)? answerSync,
  }) async {
    final api = await serveOnLoopback(
      (path, body) => path == '/v1/sync'
          ? (answerSync ?? server.process)(body)
          : jsonEncode({'id': accountId}),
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
    });
  }

  /// Writes past the app, like an answer that is applied although it must not.
  Future<void> changeLocalData(SimulatedDevice device) => device.database
      .into(device.database.shoppingLists)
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
          unawaited(Future(() => changeLocalData(device)));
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
            Future.wait([device.restart(), changeLocalData(device)]),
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
          await changeLocalData(device);
        },
        meanwhile: device.signOut,
      ),
      failsNaming('after the sign-out'),
    );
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
    final request = gate.pass((hold) => hold!.waitAt(HoldPoint.beforeSending));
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
