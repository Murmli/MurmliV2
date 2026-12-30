import 'dart:async';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/api/requests/send_api_request.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/invite_failure.dart';
import 'package:app/app/features/shopping_list/models/sharing/join_list_state.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change_state.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_actions_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../environment/loopback_guard.dart';
import '../environment/sharing/sharing_gate.dart';
import '../environment/sharing/sharing_server.dart';
import '../recording/membership/membership_operation.dart';
import '../simulated_device_setup.dart';
import 'simulated_device.dart';

const _listId = SharingServer.listId;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LoopbackGuard guard;
  late SharingServer server;
  late SimulatedDevice device;

  setUpAll(prepareDevicePlatform);

  setUp(() async {
    guard = installLoopbackGuard();
    server = SharingServer();
    device = await bootMember(server, guard: guard);
  });

  SyncScheduler schedulerOf(SimulatedDevice device) => device.incarnation.run(
    () => device.incarnation.container.read(syncSchedulerProvider),
  );

  List<MembershipOperationKind> recordedKinds() => [
    for (final operation in device.book.membershipOperations) operation.kind,
  ];

  test('an invitation is new until the device remembers it', () async {
    final first = await device.sharing.invite(_listId);
    final second = await device.sharing.invite(_listId);

    expect(first, (
      invitationId: 'invitation-1',
      rememberedId: null,
      failure: null,
      fault: null,
    ));
    expect(second, (
      invitationId: 'invitation-1',
      rememberedId: 'invitation-1',
      failure: null,
      fault: null,
    ));
    expect(recordedKinds(), [MembershipOperationKind.createInvitation]);
  });

  test('an invitation whose answer was lost is created again on the second '
      'try', () async {
    final outcome = await device.sharing.invite(
      _listId,
      fault: SharingFault.answerLost,
      repeatsAfterFailure: true,
    );

    expect(outcome, (
      invitationId: 'invitation-2',
      rememberedId: null,
      failure: null,
      fault: SharingFault.answerLost,
    ));
    expect(
      device.book.membershipOperations.map((operation) => operation.isReceived),
      [false, true],
    );
  });

  test('an open invitation is revoked, another one is not listed', () async {
    await device.sharing.invite(_listId);

    expect(await device.sharing.revoke(_listId, 'invitation-1'), (
      wasListed: true,
      rememberedId: 'invitation-1',
      failure: null,
      fault: null,
    ));
    expect((await device.sharing.revoke(_listId, 'other')).wasListed, isFalse);
    expect(recordedKinds(), [
      MembershipOperationKind.createInvitation,
      MembershipOperationKind.revokeInvitation,
      MembershipOperationKind.createInvitation,
    ]);
  });

  test('a repeated revocation succeeds after a lost request', () async {
    await device.sharing.invite(_listId);

    expect(
      await device.sharing.revoke(
        _listId,
        'invitation-1',
        fault: SharingFault.requestLost,
        repeatsAfterFailure: true,
      ),
      (
        wasListed: true,
        rememberedId: 'invitation-1',
        failure: null,
        fault: SharingFault.requestLost,
      ),
    );
    expect(recordedKinds().last, MembershipOperationKind.revokeInvitation);
  });

  test('a device joins and opens the list', () async {
    await device.sharing.invite(_listId);

    expect(await device.sharing.join('invitation-1'), (
      isListDelayed: false,
      failure: null,
      fault: null,
    ));
  });

  test('a failed join names the reason, but never the secret', () async {
    await device.sharing.invite(_listId);
    server.replacement = problemOf('scope-full');

    final outcome = await device.sharing.join('invitation-1');

    expect(outcome.failure, JoinListFailureReason.listFull);
    expect(device.book.membershipOperations.last.rejection, 'scope-full');
    expect(
      [
        '${device.invitationSecrets}',
        for (final entry in device.talker.history) entry.generateTextMessage(),
        ...device.crashReporter.calls,
      ].join('\n'),
      isNot(contains(SharingServer.secret)),
    );
  });

  test('an unreadable answer to a join fails without the secret', () async {
    await device.sharing.invite(_listId);
    server.replacement = (
      statusCode: 200,
      body: '{"secret": "${SharingServer.secret}"}',
    );

    await expectLater(
      device.sharing.join('invitation-1'),
      throwsA(
        isA<StateError>().having(
          (error) => '$error',
          'text',
          allOf(contains('join'), isNot(contains(SharingServer.secret))),
        ),
      ),
    );
  });

  test('a lost answer to leaving fails, although the server carried it '
      'out', () async {
    final outcome = await device.sharing.changeMembership(
      _listId,
      const LeaveList(),
      fault: SharingFault.answerLost,
    );

    expect(outcome, (
      failure: MembershipChangeFailureReason.unanswered,
      fault: SharingFault.answerLost,
    ));
    final operation = device.book.membershipOperations.single;
    expect(operation.isApplied, isTrue);
    expect(operation.isReceived, isFalse);
  });

  test('a repetition carries the same operation id, a later operation a new '
      'one', () async {
    const change = EndSharing();
    final repeated = await device.sharing.changeMembership(
      _listId,
      change,
      fault: SharingFault.errorAfterProcessing,
      repeatsAfterFailure: true,
    );
    await device.sharing.changeMembership(_listId, change);

    expect(repeated, (failure: null, fault: SharingFault.errorAfterProcessing));
    final [first, second, third] = [
      for (final operation in device.book.membershipOperations)
        operation.operationId,
    ];
    expect(first, isNotNull);
    expect(second, first);
    expect(third, isNot(first));
  });

  test('an offline device reports that it could not sync, and its fault spares '
      'the next operation', () async {
    await device.addItem(listId: _listId, text: 'Brot');
    device.isOffline = true;

    final invitation = await device.sharing.invite(
      _listId,
      fault: SharingFault.requestLost,
    );
    final change = await device.sharing.changeMembership(
      _listId,
      const EndSharing(),
      fault: SharingFault.requestLost,
    );

    expect(
      invitation.failure,
      const InviteFailure(InviteStep.sync, InviteFailureReason.unanswered),
    );
    expect(invitation.fault, isNull);
    expect(change, (
      failure: MembershipChangeFailureReason.notSynced,
      fault: null,
    ));
    expect(server.changes, isEmpty);

    device.isOffline = false;
    expect(await device.sharing.changeMembership(_listId, const EndSharing()), (
      failure: null,
      fault: null,
    ));
    expect(device.ledger.openCommands, isEmpty);
  });

  test('a command may be written and sent within one operation', () async {
    await device.perform((container) async {
      await container
          .read(shoppingListActionsProvider)
          .rename(_listId, 'Markt');
      await container.read(syncSchedulerProvider).syncScope(_listId);
    });

    await device.settle();

    expect(server.commands.receivedCommands.last, hasLength(1));
    expect(device.ledger.openCommands, isEmpty);
  });

  test(
    'a device rests only after a request the app still prepares and the round '
    'that follows it',
    () async {
      final scheduler = schedulerOf(device);
      server.syncDelay = const Duration(milliseconds: 200);
      final previousExchangeCount = device.book.exchanges.length;
      await device.perform((container) async {
        unawaited(
          sendApiRequest(
            container.read(apiClientProvider),
            '/v1/scopes/$_listId/leave',
            method: 'POST',
          ).then((_) => scheduler.syncNow()),
        );
      });

      await device.settle();

      expect(recordedKinds(), [MembershipOperationKind.leave]);
      expect(device.book.exchanges.skip(previousExchangeCount), hasLength(1));
      expect(scheduler.activity.value, SyncActivity.stopped);
    },
  );

  test('a restart waits for the round that still runs', () async {
    final scheduler = schedulerOf(device);
    SyncActivity? atDisposal;
    final probe = Provider<void>(
      (ref) => ref.onDispose(() => atDisposal = scheduler.activity.value),
    );
    server.syncDelay = const Duration(milliseconds: 200);
    await device.perform((container) async {
      container.read(probe);
      unawaited(scheduler.syncNow());
    });

    await device.restart();

    expect(atDisposal, SyncActivity.stopped);
  });
}
