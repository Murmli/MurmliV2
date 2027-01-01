import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../tool/sync_simulation/arguments.dart';
import '../../checks/recorded_exchanges.dart';
import '../../environment/simulation_bootstrap.dart';
import '../../environment/simulation_environment.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../simulated_device_setup.dart';
import '../courses/concurrent_course.dart';
import '../courses/drawn_step.dart';
import '../parking/random_parking.dart';
import '../run_counts.dart';
import 'account_access.dart';
import 'random_account_access.dart';

const AccountAccess _withoutAny = (
  mayWrite: false,
  mayShare: false,
  mayTakeOverOwnership: false,
);

/// Takes all rights from an account that has them and returns all to another.
RandomAccountAccess _hit({int user = 0}) =>
    (occurrence: 0, user: user, outcome: 0, combination: 0);

DrawnStep _stepWith(int number, RandomAccountAccess? accountAccess) => (
  number: number,
  step: (
    device: 0,
    clockAdvance: Duration.zero,
    action: 0,
    target: 0,
    content: 0,
  ),
  fault: null,
  clockChange: null,
  hold: null,
  serverEvent: null,
  hasClockJump: false,
  databaseEvent: null,
  accountDeletion: null,
  sharing: null,
  accountAccess: accountAccess,
);

void main() {
  late List<Json> requests;
  late List<String> protocol;
  late SimulationBootstrap simulation;
  late AccountAccessChanges changes;
  late int accessStatus;
  late int openRequestCount;
  late int maxOpenRequestCount;

  setUp(() async {
    requests = [];
    protocol = [];
    accessStatus = 204;
    openRequestCount = 0;
    maxOpenRequestCount = 0;
    final server = await serveOnLoopback(
      (_, _) =>
          jsonEncode({'serverTime': simulationStart.millisecondsSinceEpoch}),
      answerSharing: (request, body) async {
        if (request.uri.path != '/account-access') {
          return null;
        }
        requests.add(jsonDecode(body) as Json);
        openRequestCount++;
        if (openRequestCount > maxOpenRequestCount) {
          maxOpenRequestCount = openRequestCount;
        }
        await pumpEventQueue();
        openRequestCount--;
        return (statusCode: accessStatus, body: '');
      },
    );
    simulation = await SimulationBootstrap.start(
      SimulationEnvironment(
        apiUrls: [unusedAddress],
        controlUrl: addressOf(server),
      ),
      apiUrls: [unusedAddress],
    );
    simulation
      ..createUser('user 1')
      ..createUser('user 2');
    changes = AccountAccessChanges(
      environment: simulation.environment,
      book: simulation.book,
      protocol: protocol,
    );
  });

  Future<void> take(RandomAccountAccess drawn) =>
      changes.take(drawn, users: simulation.users, origin: 'step 1');

  AccountAccess latestOf(String userName) =>
      simulation.book.accountAccess.latestOf(userName);

  test('take_HitAccount_SetsAllThreeRightsOfItsSubject', () async {
    await take(_hit(user: 1));

    expect(requests, [
      {
        'subject': simulation.users[1].subject,
        'mayWrite': false,
        'mayShare': false,
        'mayTakeOverOwnership': false,
      },
    ]);
    expect(latestOf('user 1'), fullAccountAccess);
    expect(latestOf('user 2'), _withoutAny);
    expect(protocol, [
      'step 1, rights of user 2: '
          'without mayWrite, mayShare, mayTakeOverOwnership, set',
    ]);
  });

  test('take_AccountKeepsItsRights_AsksForNothing', () async {
    await take((occurrence: 0, user: 0, outcome: 1, combination: 0));

    expect(requests, isEmpty);
    expect(protocol, isEmpty);
    expect(changes.recorded, isEmpty);
  });

  test('take_LineAddedDuringTheChange_StaysAsItIs', () async {
    final change = take(_hit());
    protocol.add('another line');
    await change;

    expect(protocol, [endsWith(', set'), 'another line']);
  });

  test('take_OtherStatus_FailsWithoutANotedChange', () async {
    accessStatus = 200;

    await expectLater(take(_hit()), throwsA(isA<DioException>()));
    expect(latestOf('user 1'), fullAccountAccess);
    expect(protocol, [isNot(endsWith(', set'))]);
  });

  test('allowWriting_MissingRights_ReturnsOnlyTheRightToWrite', () async {
    await take(_hit());
    await changes.allowWriting(simulation.users.first, origin: 'step 2');
    await changes.allowWriting(simulation.users.first, origin: 'step 3');

    expect(latestOf('user 1'), (
      mayWrite: true,
      mayShare: false,
      mayTakeOverOwnership: false,
    ));
    expect(requests, hasLength(2));
    expect(
      protocol.last,
      'step 2, rights of user 1: without mayShare, mayTakeOverOwnership, set',
    );
  });

  test('take_NewAccount_StartsWithAllRights', () async {
    final user = simulation.users.first;
    await take(_hit());
    simulation.book.accountAccess.endAccount(user.name);
    simulation.replaceDeletedAccount(user);
    changes.noteNewAccount(user);

    await take(_hit());

    expect(latestOf('user 1'), _withoutAny);
    expect(requests.last['subject'], user.subject);
    expect(requests.first['subject'], isNot(user.subject));
    expect(
      [for (final entry in changes.recorded) entry.isNewAccount],
      [false, true, false],
    );
  });

  group('a batch', () {
    late ConcurrentCourse course;

    setUp(() {
      course = ConcurrentCourse((
        simulation: simulation,
        devices: [],
        protocol: protocol,
        counts: RunCounts(SimulationMode.concurrent),
      ), parking: drawParking(1));
    });

    test('takeSteps_SeveralChanges_FollowOneAnother', () async {
      await course.takeSteps([
        _stepWith(1, _hit()),
        _stepWith(2, null),
        _stepWith(3, _hit(user: 1)),
        _stepWith(4, _hit()),
      ]);

      expect(maxOpenRequestCount, 1);
      expect(protocol.skip(1), [
        startsWith('step 1, rights of user 1: without'),
        startsWith('step 3, rights of user 2: without'),
        'step 4, rights of user 1: all, set',
      ]);
      expect(latestOf('user 1'), fullAccountAccess);
      expect(latestOf('user 2'), _withoutAny);
    });

    test('takeSteps_ChangeFails_NamesItsStep', () async {
      accessStatus = 404;

      await expectLater(
        course.takeSteps([_stepWith(1, null), _stepWith(2, _hit())]),
        throwsA(isA<DioException>()),
      );
      expect(course.position, 'step 2, rights');
    });
  });
}
