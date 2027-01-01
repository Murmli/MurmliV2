import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

import '../../helpers/authentication.dart';
import '../checks/membership/expected_membership.dart';
import '../checks/membership/sharing_attempt.dart';
import '../checks/membership/sharing_outcome_rule.dart';
import '../checks/membership/sharing_request_rule.dart';
import '../checks/recorded_exchanges.dart';
import '../environment/loopback_guard.dart';
import '../environment/network_fault.dart';
import '../environment/sharing/sharing_gate.dart';
import '../environment/sharing/sharing_server.dart';
import '../environment/simulation_bootstrap.dart';
import '../environment/simulation_environment.dart';
import '../random/device_actions.dart';
import '../random/sharing/local_list.dart';
import '../random/sharing/random_sharing.dart';
import '../random/sharing/sharing_actions.dart';
import '../random/sharing/sharing_counts.dart';
import '../recording/account_access/account_access_history.dart';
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

  group('an account without a right', () {
    const invite = MembershipOperationKind.createInvitation;
    const revoke = MembershipOperationKind.revokeInvitation;
    const accept = MembershipOperationKind.acceptOwnershipOffer;

    late _AccessServer server;
    late SimulatedDevice device;
    late DeviceActions actions;
    late SharingActions sharing;

    Future<void> boot({bool isOwner = true, bool hasList = true}) async {
      final controlUrl = addressOf(
        await serveOnLoopback(
          (_, _) => jsonEncode({
            'serverTime': simulationStart.millisecondsSinceEpoch,
          }),
        ),
      );
      final simulation = await SimulationBootstrap.start(
        SimulationEnvironment(apiUrls: [unusedAddress], controlUrl: controlUrl),
        apiUrls: [unusedAddress],
      );
      server = _AccessServer(isOwner: isOwner, hasList: hasList);
      device = await bootDevice(
        guard: simulation.guard,
        apiUrls: [addressOf(await server.serve())],
      );
      await device.signIn(signInEmail);
      await device.synchronize();
      if (!hasList) {
        await device.createList('Markt');
      }
      actions = DeviceActions(simulation);
      await actions.registerFirstList(device);
      sharing = SharingActions(
        actions: actions,
        book: device.book,
        protocol: [],
        counts: SharingCounts(),
      );
    }

    /// Fails unless the checks of the runs accept it.
    Future<SharingAttempt> take(
      MembershipOperationKind kind, {
      SharingFault? requestFault,
      NetworkFault? roundFault,
      bool repeatsAfterFailure = false,
    }) async {
      final hasInvitation = server.invitationIds.isNotEmpty;
      final possible = possibleSharingKinds(
        lists: await readLocalLists(device.database, listIds: actions.listIds),
        hasInvitation: hasInvitation,
        hasInvitationToOwnList: hasInvitation,
        isOffline: false,
        displayNameChangeCount: 0,
      );
      RandomSharing drawnWith({required int fault}) => (
        occurrence: 0,
        kind: Iterable<int>.generate(100).firstWhere(
          (value) => pickSharingKind(value, possible: possible) == kind,
        ),
        target: 0,
        choice: 0,
        fault: fault,
        repetition: repeatsAfterFailure ? 1 : 0,
      );
      final drawn = drawnWith(
        fault: Iterable<int>.generate(100).firstWhere((fault) {
          final picked = pickSharingFault(drawnWith(fault: fault));
          return picked.request == requestFault &&
              picked.round?.fault == roundFault;
        }),
      );
      final attempt = (await sharing.take(device, drawn, origin: 'step 1'))!;
      final lists = await device.database
          .select(device.database.shoppingLists)
          .get();
      expect(attempt.kind, kind);
      expect([
        ...checkSharingRequests(attempt),
        ...checkSharingOutcome(
          attempt,
          view: (
            access: !server.hasList
                ? ScopeAccess.missingScope
                : server.isOwner
                ? ScopeAccess.owner
                : ScopeAccess.member,
            joinRejection: null,
            isInvitationOpen: server.invitationIds.contains,
          ),
          isListShown: lists.isNotEmpty,
          exchanges: device.book.exchanges,
        ),
      ], isEmpty);
      return attempt;
    }

    Future<void> lose(AccountAccess access) async {
      server.access = access;
      await device.synchronize();
    }

    List<String?> rejectionsOf(SharingAttempt attempt) => [
      for (final operation in attempt.operations) operation.rejection,
    ];

    test('invites nobody once the device knows', () async {
      await boot();
      await lose(withoutSharing);

      final attempt = await take(invite);

      expect(attempt.outcome, SharingOutcome.rightMissing);
      expect(attempt.operations, isEmpty);
      expect(attempt.rightsBefore, withoutSharing);
    });

    test('is refused an invitation before the device knows', () async {
      await boot();
      server.access = withoutSharing;

      final attempt = await take(invite);

      expect(attempt.outcome, SharingOutcome.rightMissing);
      expect(rejectionsOf(attempt), ['account-may-not-share']);
      expect(attempt.rightsBefore, fullAccountAccess);
      expect(attempt.rightsAfter, withoutSharing);
    });

    test('gets its right to share back after the refusal', () async {
      await boot();
      server
        ..access = withoutSharing
        ..onDecision = () => server.access = fullAccountAccess;

      final attempt = await take(invite);

      expect(attempt.outcome, SharingOutcome.lossUnknown);
      expect(rejectionsOf(attempt), ['account-may-not-share']);
    });

    test('does not learn why its invitation was refused', () async {
      await boot();
      server.access = withoutSharing;

      final attempt = await take(invite, roundFault: NetworkFault.requestLost);

      expect(attempt.outcome, SharingOutcome.lossUnknown);
      expect(attempt.rightsAfter, fullAccountAccess);
    });

    test('invites again once the first round returns the right', () async {
      await boot();
      await lose(withoutSharing);
      await device.renameList(_AccessServer.listId, 'Markt');
      server.access = fullAccountAccess;

      final attempt = await take(invite);

      expect(attempt.outcome, SharingOutcome.done);
      expect(rejectionsOf(attempt), [null]);
      expect(attempt.rightsBefore, withoutSharing);
    });

    test('invites nobody once the first round takes the right', () async {
      await boot();
      await device.renameList(_AccessServer.listId, 'Markt');
      server.access = withoutSharing;

      final attempt = await take(invite);

      expect(attempt.outcome, SharingOutcome.rightMissing);
      expect(attempt.operations, isEmpty);
      expect(attempt.rightsBefore, fullAccountAccess);
    });

    for (final isKnown in [true, false]) {
      test('revokes an invitation, known: $isKnown', () async {
        await boot();
        await take(invite);
        await device.restart();
        server.access = withoutSharing;
        if (isKnown) {
          await device.synchronize();
        }

        final attempt = await take(revoke);

        expect(attempt.outcome, SharingOutcome.done);
        expect(rejectionsOf(attempt), [
          if (!isKnown) 'account-may-not-share',
          null,
        ]);
        expect(server.invitationIds, isEmpty);
      });
    }

    test('gets its right to share back before it could revoke', () async {
      await boot();
      await take(invite);
      await device.restart();
      server
        ..access = withoutSharing
        ..onDecision = () => server.access = fullAccountAccess;

      final attempt = await take(revoke);

      expect(attempt.outcome, SharingOutcome.lossUnknown);
      expect(rejectionsOf(attempt), ['account-may-not-share']);
    });

    for (final isKnown in [true, false]) {
      test('is refused the ownership, known: $isKnown', () async {
        await boot(isOwner: false);
        server.access = withoutTakingOver;
        if (isKnown) {
          await device.synchronize();
        }

        final attempt = await take(accept);

        expect(attempt.outcome, SharingOutcome.rightMissing);
        expect(rejectionsOf(attempt), ['account-may-not-take-over-ownership']);
      });
    }

    test('gets its right to the ownership back after the refusal', () async {
      await boot(isOwner: false);
      server
        ..access = withoutTakingOver
        ..onDecision = () => server.access = fullAccountAccess;

      final attempt = await take(accept);

      expect(attempt.outcome, SharingOutcome.lossUnknown);
      expect(rejectionsOf(attempt), ['account-may-not-take-over-ownership']);
    });

    test('gets the first decision again for a repeated request', () async {
      await boot(isOwner: false);
      server
        ..access = withoutTakingOver
        ..onDecision = () => server.access = fullAccountAccess;

      final attempt = await take(
        accept,
        requestFault: SharingFault.answerLost,
        repeatsAfterFailure: true,
      );

      expect(attempt.outcome, SharingOutcome.lossUnknown);
      expect(rejectionsOf(attempt), [
        'account-may-not-take-over-ownership',
        'account-may-not-take-over-ownership',
      ]);
    });

    test('loses its new list while it invites to it', () async {
      for (final (access, rejections) in [
        (withoutWriting, ['scope-not-found', 'scope-not-found']),
        (
          (mayWrite: false, mayShare: false, mayTakeOverOwnership: false),
          <String>[],
        ),
      ]) {
        await boot(hasList: false);
        server.access = access;

        final attempt = await take(invite);

        expect(attempt.outcome, SharingOutcome.failed);
        expect(rejectionsOf(attempt), rejections);
        expect(
          await readLocalLists(device.database, listIds: actions.listIds),
          isEmpty,
        );
      }
    });
  });
}

/// Answers one device that has the list [listId] and decides by [access].
class _AccessServer {
  _AccessServer({required this.isOwner, required this.hasList});

  static const listId = 'list';

  /// Otherwise the device is offered the list.
  final bool isOwner;
  final bool hasList;
  var access = fullAccountAccess;
  final invitationIds = <String>[];

  /// By the id of the operation.
  final _decisions = <String, ServedAnswer>{};

  /// Runs after every new decision about sharing.
  void Function()? onDecision;

  Future<HttpServer> serve() => serveOnLoopback((path, body) {
    if (path != '/v1/sync') {
      return jsonEncode({
        'id': accountId,
        'displayName': 'Murmli',
        'displayNameConfirmed': true,
      });
    }
    return _answerSync(jsonDecode(body) as Json);
  }, answerSharing: (request, _) => _answerSharing(request));

  String _answerSync(Json request) {
    final commands = (request['commands']! as List<Object?>).cast<Json>();
    final results = [
      for (final command in commands)
        access.mayWrite
            ? resultOf(command, 'applied')
            : resultOf(command, 'rejected', reason: 'accountMayNotWrite'),
    ];
    return jsonEncode({
      ...jsonDecode(syncResponseWith(results)) as Json,
      'scopes': [
        personalBlock(access: access),
        if (hasList)
          listBlock(
            listId,
            records: [listRecord(listId)],
            fullState: true,
            members: [
              memberEntry(
                'own',
                name: 'Murmli',
                role: isOwner ? 'owner' : 'member',
                isOwn: true,
                ownershipOffered: !isOwner,
              ),
              if (!isOwner) memberEntry('anna', name: 'Anna', role: 'owner'),
            ],
          ),
      ],
    });
  }

  ServedAnswer? _answerSharing(HttpRequest request) {
    if (request.uri.pathSegments case ['v1', 'scopes', _, ...final action]) {
      if (!hasList) {
        return problemOf('scope-not-found', statusCode: HttpStatus.notFound);
      }
      if (request.method == 'GET') {
        return _listInvitations();
      }
      final operationId = request.headers.value('Murmli-Operation-Id');
      if (_decisions[operationId] case final decision?) {
        return decision;
      }
      final decision = _decide(action);
      if (operationId != null) {
        _decisions[operationId] = decision;
      }
      onDecision?.call();
      return decision;
    }
    return null;
  }

  ServedAnswer _listInvitations() => (
    statusCode: HttpStatus.ok,
    body: jsonEncode({
      'invitations': [
        for (final id in invitationIds)
          {'invitationId': id, 'expiresAt': _expiresAt},
      ],
      'serverTime': simulationStart.millisecondsSinceEpoch,
    }),
  );

  ServedAnswer _decide(List<String> action) {
    switch (action) {
      case ['invitations'] when !access.mayShare:
        return problemOf(
          'account-may-not-share',
          statusCode: HttpStatus.forbidden,
        );
      case ['invitations']:
        invitationIds.add('invitation-${invitationIds.length + 1}');
        return (
          statusCode: HttpStatus.ok,
          body: jsonEncode({
            'invitationId': invitationIds.last,
            'link':
                'https://invite.test/invite#${'x' * 42}${invitationIds.length}',
            'expiresAt': _expiresAt,
          }),
        );
      case ['invitations', final invitationId]:
        invitationIds.remove(invitationId);
      case ['ownership-offer', 'accept'] when !access.mayTakeOverOwnership:
        return problemOf(
          'account-may-not-take-over-ownership',
          statusCode: HttpStatus.forbidden,
        );
    }
    return (statusCode: HttpStatus.noContent, body: '');
  }

  static final _expiresAt = simulationStart
      .add(const Duration(days: 1))
      .millisecondsSinceEpoch;
}
