import 'dart:io';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../checks/recorded_exchanges.dart';
import '../../device/simulated_device.dart';
import '../../recording/membership/membership_operation.dart';
import '../../simulated_device_setup.dart';
import '../loopback_guard.dart';
import '../routed_secure_storage.dart';
import 'sharing_gate.dart';
import 'sharing_server.dart';

const _scopePath = '/v1/scopes/list';
const _operationId = 'operation';

typedef _Change = ({
  MembershipOperationKind kind,
  String method,
  String path,
  Json? data,
  String? operationId,
  String? invitationId,
  String? memberId,
});

_Change _change(
  MembershipOperationKind kind,
  String method,
  String path, {
  Json? data,
  String? operationId = _operationId,
  String? invitationId,
  String? memberId,
}) => (
  kind: kind,
  method: method,
  path: path,
  data: data,
  operationId: operationId,
  invitationId: invitationId,
  memberId: memberId,
);

final _changes = [
  _change(
    MembershipOperationKind.revokeInvitation,
    'DELETE',
    '$_scopePath/invitations/invitation-1',
    operationId: null,
    invitationId: 'invitation-1',
  ),
  _change(
    MembershipOperationKind.join,
    'POST',
    '/v1/invitations/join',
    data: {'secret': SharingServer.secret},
    invitationId: 'invitation-1',
  ),
  _change(
    MembershipOperationKind.removeMember,
    'DELETE',
    '$_scopePath/members/member',
    memberId: 'member',
  ),
  _change(MembershipOperationKind.leave, 'POST', '$_scopePath/leave'),
  _change(
    MembershipOperationKind.endSharing,
    'POST',
    '$_scopePath/end-sharing',
  ),
  _change(
    MembershipOperationKind.offerOwnership,
    'PUT',
    '$_scopePath/ownership-offer',
    data: {'memberId': 'member'},
    memberId: 'member',
  ),
  _change(
    MembershipOperationKind.withdrawOwnershipOffer,
    'DELETE',
    '$_scopePath/ownership-offer',
  ),
  _change(
    MembershipOperationKind.acceptOwnershipOffer,
    'POST',
    '$_scopePath/ownership-offer/accept',
  ),
  _change(
    MembershipOperationKind.declineOwnershipOffer,
    'POST',
    '$_scopePath/ownership-offer/decline',
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late SharingServer server;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
  });

  setUp(() {
    guard = LoopbackGuard();
    server = SharingServer();
    HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
    addTearDown(() => HttpOverrides.global = null);
  });

  Future<Response<String>> request(
    SimulatedDevice device,
    String method,
    String path, {
    Json? data,
    String? operationId,
  }) => device.incarnation.run(
    () => device.incarnation.container
        .read(apiClientProvider)
        .request<String>(
          path,
          data: data,
          options: Options(
            method: method,
            headers: {'Murmli-Operation-Id': ?operationId},
            validateStatus: (_) => true,
          ),
        ),
  );

  Future<Response<String>> createInvitation(SimulatedDevice device) =>
      request(device, 'POST', '$_scopePath/invitations');

  Future<Response<String>> send(SimulatedDevice device, _Change change) =>
      request(
        device,
        change.method,
        change.path,
        data: change.data,
        operationId: change.operationId,
      );

  Matcher failsWithoutQuoting(String text) => throwsA(
    isA<StateError>().having(
      (error) => error.message,
      'message',
      allOf(contains('device a'), isNot(contains(text))),
    ),
  );

  group('the book has', () {
    test('a creation with the invitation, but not its secret', () async {
      final device = await bootMember(server, guard: guard);

      await createInvitation(device);

      final operation = device.book.membershipOperations.single;
      expect(operation.kind, MembershipOperationKind.createInvitation);
      expect(operation.deviceName, 'device a');
      expect(operation.userName, defaultUserName);
      expect(operation.scopeId, SharingServer.listId);
      expect(operation.invitationId, 'invitation-1');
      expect(
        operation.expiresAt,
        simulationStart.add(const Duration(days: 1)).millisecondsSinceEpoch,
      );
      expect(operation.operationId, isNull);
      expect(operation.isApplied, isTrue);
      expect(operation.isReceived, isTrue);
      expect(operation.precedingExchangeCount, device.book.exchanges.length);
    });

    test('the time of the server and the commands of the list that still '
        'wait', () async {
      final device = await bootMember(server, guard: guard);
      await device.addItem(listId: SharingServer.listId, text: 'Milch');
      final waitingIds = await device.readWaitingCommandIds(
        SharingServer.listId,
      );

      await createInvitation(device);
      await request(
        device,
        'POST',
        '/v1/invitations/join',
        data: {'secret': SharingServer.secret},
      );

      final [creation, join] = device.book.membershipOperations;
      expect(creation.serverTime, simulationStart.millisecondsSinceEpoch);
      expect(waitingIds, isNotEmpty);
      expect(creation.waitingCommandIds, waitingIds);
      expect(join.waitingCommandIds, isEmpty);
    });

    test('a changed display name', () async {
      final device = await bootMember(server, guard: guard);

      await request(
        device,
        'PUT',
        '/v1/users/me/display-name',
        data: {'displayName': 'Murmli'},
      );

      final operation = device.book.membershipOperations.single;
      expect(operation.kind, MembershipOperationKind.changeDisplayName);
      expect(operation.displayName, 'Murmli');
      expect(operation.scopeId, isNull);
      expect(operation.isApplied, isTrue);
    });

    for (final change in _changes) {
      for (final rejection in [null, 'scope-not-found']) {
        final result = rejection == null ? 'applied' : 'rejected';
        test('${change.kind.name} that is $result', () async {
          final device = await bootMember(server, guard: guard);
          await createInvitation(device);
          server.replacement = rejection == null ? null : problemOf(rejection);

          await send(device, change);

          final operation = device.book.membershipOperations.last;
          expect(operation.kind, change.kind);
          expect(operation.scopeId, SharingServer.listId);
          expect(operation.invitationId, change.invitationId);
          expect(operation.memberId, change.memberId);
          expect(operation.operationId, change.operationId);
          expect(operation.rejection, rejection);
          expect(operation.isReceived, isTrue);
        });
      }
    }

    test('neither a preview nor the open invitations', () async {
      final device = await bootMember(server, guard: guard);

      await request(device, 'GET', '$_scopePath/invitations');
      await request(
        device,
        'POST',
        '/v1/invitations/preview',
        data: {'secret': SharingServer.secret},
      );

      expect(device.book.membershipOperations, isEmpty);
    });
  });

  for (final (description, statusCode, body) in [
    ('an unreadable invitation', 200, '{"link": "${SharingServer.secret}'),
    ('an error without a type', 500, '{"secret": "${SharingServer.secret}"}'),
  ]) {
    test('$description fails the run without quoting it', () async {
      final device = await bootMember(server, guard: guard);
      server.replacement = (statusCode: statusCode, body: body);

      await createInvitation(device);

      expect(guard.throwIfViolated, failsWithoutQuoting(SharingServer.secret));
    });
  }

  test('an unknown change in a list fails the run', () async {
    final device = await bootMember(server, guard: guard);

    await expectLater(
      request(device, 'POST', '$_scopePath/unknown'),
      throwsA(isA<DioException>()),
    );

    expect(server.changes, isEmpty);
    expect(guard.throwIfViolated, throwsStateError);
  });

  test('sharing requests alternate between the instances without changing the '
      'turn of the sync', () async {
    final device = await bootMember(server, guard: guard, instanceCount: 2);

    for (var attempt = 0; attempt < 3; attempt++) {
      await request(device, 'GET', '$_scopePath/invitations');
    }
    await device.synchronize();
    await request(
      device,
      'PUT',
      '/v1/users/me/display-name',
      data: {'displayName': 'Murmli'},
    );

    expect(server.pathsByInstance, [
      [
        '/v1/users/me',
        '/v1/sync',
        '$_scopePath/invitations',
        '$_scopePath/invitations',
        '/v1/users/me/display-name',
      ],
      ['$_scopePath/invitations', '/v1/sync'],
    ]);
  });

  group('the fault', () {
    final leave = _changes.singleWhere(
      (change) => change.kind == MembershipOperationKind.leave,
    );

    for (final (fault, statusCode, isProcessed) in [
      (SharingFault.requestLost, null, false),
      (SharingFault.serverUnavailable, 502, false),
      (SharingFault.answerLost, null, true),
      (SharingFault.errorAfterProcessing, 500, true),
    ]) {
      test('${fault.name} hides what the server did', () async {
        final device = await bootMember(server, guard: guard);
        device.sharingGate.arm(fault);

        final response = send(device, leave);
        if (statusCode == null) {
          await expectLater(response, throwsA(isA<DioException>()));
        } else {
          expect((await response).statusCode, statusCode);
        }

        expect(server.changes, hasLength(isProcessed ? 1 : 0));
        expect(
          [
            for (final operation in device.book.membershipOperations)
              (operation.rejection, operation.isReceived),
          ],
          [if (isProcessed) (null, false)],
        );
        expect(device.sharingGate.disarm(), fault);
        expect((await send(device, leave)).statusCode, 204);
      });
    }

    test('passes by a sync, a preview and a display name', () async {
      final device = await bootMember(server, guard: guard);
      device.sharingGate.arm(SharingFault.requestLost);

      expect(await device.synchronize(), isNull);
      await request(device, 'GET', '$_scopePath/invitations');
      await request(
        device,
        'PUT',
        '/v1/users/me/display-name',
        data: {'displayName': 'Murmli'},
      );

      expect(device.book.membershipOperations, hasLength(1));
      expect(device.sharingGate.disarm(), isNull);
      expect((await send(device, leave)).statusCode, 204);
    });
  });
}
