import 'dart:async';

import 'package:app/app/core/account_status/account_rights_provider.dart';
import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/sharing/text_sharer_provider.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/invite_failure.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/invite_state.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/remembered_invitation.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/invite/invite_to_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/invite/remembered_invitations_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../../helpers/account_statuses.dart';
import '../../../../../../helpers/authentication.dart';
import '../../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../core/sync/sync_test_setup.dart';
import '../../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

void main() {
  const listId = 'list';
  const invitationsPath = '/v1/scopes/$listId/invitations';
  late SyncTestHarness harness;
  late ProviderContainer container;
  late FakeInvitationServer server;
  late _FailingRememberedInvitations rememberedInvitations;
  late List<String> sharedTexts;

  setUp(() async {
    rememberedInvitations = _FailingRememberedInvitations();
    sharedTexts = [];
    harness = await SyncTestHarness.start(
      dataTypes: const [
        AccountStatusDataType(),
        ShoppingListDataType(),
        ShoppingListItemDataType(),
      ],
      overrides: [
        rememberedInvitationsProvider.overrideWith(() => rememberedInvitations),
        textSharerProvider.overrideWithValue((text, {origin}) async {
          sharedTexts.add(text);
          return true;
        }),
      ],
    );
    container = harness.container..listen(accountRightsProvider, (_, _) {});
    await harness.completeFirstRound(
      scopes: [listBlock(listId, 'Wocheneinkauf')],
    );
    server = FakeInvitationServer()
      ..scopes = const []
      // The clock of the device is wrong by three hours.
      ..clock = Clock(() => harness.now.add(const Duration(hours: 3)))
      ..connect(container);
  });

  Future<void> settle() => pumpEventQueue(times: 200);

  Future<ProviderSubscription<InviteState>> open([String id = listId]) async {
    final sheet = container.listen(inviteToListProvider(id), (_, _) {});
    await settle();
    return sheet;
  }

  Future<void> close(ProviderSubscription<InviteState> sheet) async {
    sheet.close();
    await settle();
  }

  InviteToList invite() =>
      container.read(inviteToListProvider(listId).notifier);

  InviteOpened opened() =>
      container.read(inviteToListProvider(listId)) as InviteOpened;

  RememberedInvitation? remembered() =>
      container.read(rememberedInvitationsProvider)[listId];

  List<String> openIds() => [
    for (final invitation in opened().openInvitations) invitation.invitationId,
  ];

  int createdCount() => server.countOf(invitationsPath);
  int listedCount() => server.countOf(invitationsPath, method: 'GET');

  void setForeground({required bool isForeground}) =>
      container.read(appForegroundProvider.notifier).state = isForeground;

  Future<void> returnToForeground() async {
    setForeground(isForeground: false);
    await settle();
    setForeground(isForeground: true);
    await settle();
  }

  int roundCount() => server.countOf('/v1/sync');

  void announceStatus(AccountStatus status) =>
      server.accountStatus = (scopeId: personalScopeId, status: status);

  Future<void> receiveStatus(AccountStatus status) async {
    announceStatus(status);
    await container.read(syncSchedulerProvider).syncNow();
    await settle();
  }

  void addOlderInvitation() => server.invitationEnds['older'] = server.clock
      .now()
      .add(const Duration(minutes: 5));

  test('the remaining time follows the clock of the server, and the first one '
      'is the full validity', () async {
    await open();

    expect(remembered()?.link, server.createdLinks.single);
    expect(remembered()?.fullValidity, const Duration(hours: 1));
    expect(
      opened().shownInvitation?.expiresAt,
      harness.now.add(const Duration(hours: 1)),
    );
  });

  test('an invitation that ended on another device is replaced', () async {
    await close(await open());
    server.invitationEnds.clear();

    await open();

    expect(createdCount(), 2);
    expect(opened().shownInvitationId, 'invitation-2');
    expect(remembered()?.link, server.createdLinks.last);
  });

  test('a remembered invitation is not shown while nobody knows whether it is '
      'still open, and the retry reuses it', () async {
    await close(await open());
    final listInvitations = server.listInvitations;
    server.listInvitations = (_) async => ResponseBody.fromString('', 503);

    await open();

    expect(
      container.read(inviteToListProvider(listId)),
      const InviteFailed(
        InviteFailure(InviteStep.load, InviteFailureReason.failed),
      ),
    );
    server.listInvitations = listInvitations;
    invite().retry();
    await settle();
    expect(opened().shownInvitationId, 'invitation-1');
    expect(createdCount(), 1);
  });

  test('a list created without a network reaches the server before the '
      'request', () async {
    final newListId = await container
        .read(shoppingListRepositoryProvider)
        .createList('Neu');
    server.requests.clear();

    await open(newListId);

    final paths = [
      for (final request in server.requests)
        if (request.uri.path != '/v1/sync' ||
            sentCommandIds(request.data as RequestBody).isNotEmpty)
          request.uri.path,
    ];
    expect(paths.take(2), ['/v1/sync', '/v1/scopes/$newListId/invitations']);
  });

  test('without a successful sync no request goes out, and the retry starts '
      'with the sync', () async {
    final newListId = await container
        .read(shoppingListRepositoryProvider)
        .createList('Neu');
    server.scopes = null;

    final sheet = await open(newListId);

    expect(
      sheet.read(),
      const InviteFailed(
        InviteFailure(InviteStep.sync, InviteFailureReason.unanswered),
      ),
    );
    expect(
      server.requests.where((request) => request.uri.path != '/v1/sync'),
      isEmpty,
    );
    server.scopes = const [];
    container.read(inviteToListProvider(newListId).notifier).retry();
    await settle();
    expect(sheet.read(), isA<InviteOpened>());
  });

  test('an unknown list gets one more round and one second attempt', () async {
    var isKnown = false;
    final createInvitation = server.createInvitation;
    server.createInvitation = (request) async {
      if (isKnown) {
        return createInvitation(request);
      }
      isKnown = true;
      return problem(404, 'scope-not-found');
    };

    await open();

    expect(createdCount(), 2);
    expect(opened().shownInvitationId, 'invitation-1');
    final afterFirstAttempt = server.requests
        .skipWhile((request) => request.uri.path != invitationsPath)
        .skip(1);
    expect(afterFirstAttempt.first.uri.path, '/v1/sync');
  });

  test('a list that stays unknown gets no third attempt', () async {
    server.createInvitation = (_) async => problem(404, 'scope-not-found');

    final sheet = await open();

    expect(createdCount(), 2);
    expect(
      sheet.read(),
      const InviteFailed(
        InviteFailure(InviteStep.create, InviteFailureReason.failed),
      ),
    );
  });

  test('an unknown list gets no second attempt when the sheet closes during '
      'the round', () async {
    final gate = Completer<void>();
    server.createInvitation = (_) async {
      server.syncGate = gate;
      return problem(404, 'scope-not-found');
    };
    final sheet = await open();
    expect(createdCount(), 1);
    expect(server.requests.last.uri.path, '/v1/sync');

    await close(sheet);
    gate.complete();
    await settle();

    expect(createdCount(), 1);
  });

  test('when only the open invitations fail after creating, the code stays '
      'and the retry never creates again', () async {
    final listInvitations = server.listInvitations;
    server.listInvitations = (_) async => ResponseBody.fromString('', 503);

    await open();

    expect(opened().shownInvitationId, 'invitation-1');
    expect(opened().shownInvitation, isNull);
    expect(opened().failure?.step, InviteStep.load);
    server.listInvitations = listInvitations;
    harness.now = harness.now.add(const Duration(minutes: 1));
    invite().retry();
    await settle();

    expect(createdCount(), 1);
    expect(opened().failure, isNull);
    expect(opened().shownInvitationId, 'invitation-1');
    expect(remembered()?.fullValidity, const Duration(minutes: 59));
  });

  test('a server that leaves out a new invitation does not get asked for '
      'another one', () async {
    server.listInvitations = (_) async =>
        jsonResponse({'invitations': const <Object?>[], 'serverTime': 0});

    await open();

    expect(createdCount(), 1);
    expect(opened().shownInvitationId, isNull);
    expect(remembered(), isNull);
  });

  group('revoking', () {
    test('the shown invitation removes it, and only the button creates '
        'another one', () async {
      await open();

      invite().revoke('invitation-1');
      await settle();
      await returnToForeground();

      expect(remembered(), isNull);
      expect(opened().shownInvitationId, isNull);
      expect(openIds(), isEmpty);
      expect(createdCount(), 1);
      invite().create();
      invite().create();
      await settle();
      expect(createdCount(), 2);
      expect(opened().shownInvitationId, 'invitation-2');
    });

    test('another one keeps the shown invitation', () async {
      server.invitationEnds['older'] = server.clock.now().add(
        const Duration(minutes: 5),
      );
      await open();
      expect(openIds(), ['older', 'invitation-1']);

      invite().revoke('older');
      await settle();

      expect(openIds(), ['invitation-1']);
      expect(opened().shownInvitationId, 'invitation-1');
      expect(opened().revokingInvitationId, isNull);
    });

    test('waits for a list of the open invitations that is on its way, so '
        'that does not bring the invitation back', () async {
      await open();
      final gate = Completer<void>();
      final listInvitations = server.listInvitations;
      server.listInvitations = (request) async {
        final answer = await listInvitations(request);
        await gate.future;
        return answer;
      };
      await returnToForeground();

      invite().revoke('invitation-1');
      await settle();
      expect(
        server.countOf('$invitationsPath/invitation-1', method: 'DELETE'),
        0,
      );
      gate.complete();
      await settle();

      expect(openIds(), isEmpty);
      expect(remembered(), isNull);
      expect(createdCount(), 1);
    });

    test('that fails keeps the invitation and says so', () async {
      server.revokeInvitation = (_) async => ResponseBody.fromString('', 503);
      await open();

      invite().revoke('invitation-1');
      await settle();

      expect(opened().shownInvitationId, 'invitation-1');
      expect(opened().revokingInvitationId, isNull);
      expect(opened().failure?.step, InviteStep.revoke);
    });
  });

  group('while the sheet is open', () {
    test('an expired invitation is replaced', () async {
      await open();
      harness.now = harness.now.add(const Duration(hours: 1));

      invite().expire('invitation-1');
      await settle();

      expect(createdCount(), 2);
      expect(opened().shownInvitationId, 'invitation-2');
      expect(openIds(), ['invitation-2']);
    });

    test('an invitation that expired in the background is replaced only on '
        'the return', () async {
      await open();
      setForeground(isForeground: false);
      harness.now = harness.now.add(const Duration(hours: 2));

      invite().expire('invitation-1');
      await settle();
      expect(createdCount(), 1);
      setForeground(isForeground: true);
      await settle();

      expect(createdCount(), 2);
      expect(opened().shownInvitationId, 'invitation-2');
    });

    test('the return to the foreground reads the open invitations and '
        'replaces one that ended meanwhile', () async {
      await open();
      await returnToForeground();
      expect(listedCount(), 2);
      expect(createdCount(), 1);

      server.invitationEnds.clear();
      await returnToForeground();

      expect(opened().shownInvitationId, 'invitation-2');
    });

    test('another invitation that expires leaves the list', () async {
      server.invitationEnds['older'] = server.clock.now().add(
        const Duration(minutes: 5),
      );
      await open();

      invite().expire('older');

      expect(openIds(), ['invitation-1']);
      expect(createdCount(), 1);
    });
  });

  test('too many open invitations: they are listed, and after revoking one '
      'another can be created', () async {
    for (final id in ['first', 'second']) {
      server.invitationEnds[id] = server.clock.now().add(
        const Duration(minutes: 5),
      );
    }
    final createInvitation = server.createInvitation;
    server.createInvitation = (request) async =>
        server.invitationEnds.length > 1
        ? problem(409, 'invitation-limit-reached')
        : createInvitation(request);

    await open();

    expect(opened().failure?.reason, InviteFailureReason.limitReached);
    expect(openIds(), ['first', 'second']);
    invite().revoke('first');
    await settle();
    invite().create();
    await settle();
    expect(opened().shownInvitationId, 'invitation-1');
    expect(opened().failure, isNull);
  });

  group('next to an invitation that could not be created', () {
    const unansweredCreate = InviteFailure(
      InviteStep.create,
      InviteFailureReason.unanswered,
    );

    Future<ResponseBody> withoutAnswer(RequestOptions request) async =>
        throw DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
        );

    for (final (status, type, reason) in const [
      (429, 'rate-limited', InviteFailureReason.rateLimited),
      (403, 'account-may-not-share', InviteFailureReason.mayNotShare),
    ]) {
      test(
        'an open one is listed and can be revoked: ${reason.name}',
        () async {
          addOlderInvitation();
          server.createInvitation = (_) async => problem(status, type);

          await open();

          expect(opened().failure, InviteFailure(InviteStep.create, reason));
          expect(openIds(), ['older']);
          invite().revoke('older');
          await settle();
          expect(openIds(), isEmpty);
          expect(server.invitationEnds, isEmpty);
        },
      );
    }

    test('one that the server created without an answer arriving is '
        'listed', () async {
      final createInvitation = server.createInvitation;
      server.createInvitation = (request) async {
        await createInvitation(request);
        return withoutAnswer(request);
      };

      await open();

      expect(opened().failure, unansweredCreate);
      expect(opened().shownInvitationId, isNull);
      expect(openIds(), ['invitation-1']);
    });

    test('the failure appears before the open ones, and a retry neither waits '
        'for them nor is undone by them', () async {
      addOlderInvitation();
      final createInvitation = server.createInvitation;
      final listInvitations = server.listInvitations;
      final gate = Completer<void>();
      server
        ..createInvitation = withoutAnswer
        ..listInvitations = (request) async {
          await gate.future;
          return listInvitations(request);
        };
      final sheet = await open();
      expect(sheet.read(), const InviteFailed(unansweredCreate));

      server
        ..createInvitation = createInvitation
        ..listInvitations = listInvitations;
      invite().retry();
      await settle();
      expect(opened().shownInvitationId, 'invitation-1');
      gate.complete();
      await settle();

      expect(opened().shownInvitationId, 'invitation-1');
      expect(opened().failure, isNull);
    });

    test('the failure stays when the open ones cannot be loaded '
        'either', () async {
      server
        ..createInvitation = withoutAnswer
        ..listInvitations = withoutAnswer;

      final sheet = await open();

      expect(listedCount(), 1);
      expect(sheet.read(), const InviteFailed(unansweredCreate));
    });

    test('nothing is loaded for someone who no longer owns the list', () async {
      server.createInvitation = (_) async => problem(403, 'not-scope-owner');

      await open();

      expect(listedCount(), 0);
    });
  });

  group('an account that may not share', () {
    test('creates nothing on opening, on the return or on request', () async {
      await receiveStatus(onlyWritingStatus);

      await open();
      invite().create();
      await returnToForeground();

      expect(opened(), const InviteOpened());
      expect(listedCount(), 2);
      expect(createdCount(), 0);
    });

    test('revokes an open invitation without a new one', () async {
      addOlderInvitation();
      await receiveStatus(onlyWritingStatus);
      await open();
      expect(openIds(), ['older']);

      invite().revoke('older');
      await settle();
      await returnToForeground();

      expect(server.invitationEnds, isEmpty);
      expect(openIds(), isEmpty);
      expect(createdCount(), 0);
    });

    test('keeps the remembered invitation, does not show or send it, and '
        'revoking forgets it', () async {
      await close(await open());
      await receiveStatus(onlyWritingStatus);

      await open();
      await invite().sendLink();

      expect(opened().shownInvitationId, isNull);
      expect(openIds(), ['invitation-1']);
      expect(remembered(), isNotNull);
      expect(sharedTexts, isEmpty);
      invite().revoke('invitation-1');
      await settle();
      expect(remembered(), isNull);
      expect(createdCount(), 1);
    });

    test('repeats only the loading of the open invitations', () async {
      await receiveStatus(onlyWritingStatus);
      addOlderInvitation();
      final listInvitations = server.listInvitations;
      server.listInvitations = (_) async => ResponseBody.fromString('', 503);
      await open();

      server.listInvitations = listInvitations;
      invite().retry();
      await settle();

      expect(openIds(), ['older']);
      expect(opened().failure, isNull);
      expect(createdCount(), 0);
    });
  });

  group('when the right to share goes while the sheet is open', () {
    test('the shown invitation disappears but stays remembered, and with the '
        'right back only the button creates one', () async {
      await open();

      await receiveStatus(onlyWritingStatus);

      expect(opened().shownInvitationId, isNull);
      expect(openIds(), ['invitation-1']);
      expect(remembered(), isNotNull);

      await receiveStatus(creditsStatus);
      await returnToForeground();
      expect(opened().shownInvitationId, isNull);
      expect(createdCount(), 1);

      invite().create();
      await settle();
      expect(createdCount(), 2);
      expect(opened().shownInvitationId, 'invitation-2');
    });

    test('an invitation that expires then is not replaced, also not once the '
        'right is back', () async {
      await open();
      await receiveStatus(onlyWritingStatus);
      harness.now = harness.now.add(const Duration(hours: 1));

      invite().expire('invitation-1');
      await returnToForeground();
      await receiveStatus(creditsStatus);
      await returnToForeground();

      expect(openIds(), isEmpty);
      expect(remembered(), isNull);
      expect(createdCount(), 1);
    });

    test('a failed creation gives way to the open invitations', () async {
      addOlderInvitation();
      server.createInvitation = (_) async =>
          problem(409, 'invitation-limit-reached');
      await open();
      expect(opened().failure?.reason, InviteFailureReason.limitReached);

      await receiveStatus(onlyWritingStatus);

      expect(opened().failure, isNull);
      expect(openIds(), ['older']);
      expect(createdCount(), 1);
    });

    test('the failure of someone who no longer owns the list stays', () async {
      server.createInvitation = (_) async => problem(403, 'not-scope-owner');
      final sheet = await open();
      const notOwner = InviteFailed(
        InviteFailure(InviteStep.create, InviteFailureReason.notOwner),
      );
      expect(sheet.read(), notOwner);

      await receiveStatus(onlyWritingStatus);

      expect(container.read(accountRightsProvider).mayShare, isFalse);
      expect(sheet.read(), notOwner);
    });

    test('an invitation already being created is listed, not shown', () async {
      final gate = Completer<void>();
      final createInvitation = server.createInvitation;
      server.createInvitation = (request) async {
        await gate.future;
        return createInvitation(request);
      };
      await open();

      await receiveStatus(onlyWritingStatus);
      gate.complete();
      await settle();

      expect(opened().shownInvitationId, isNull);
      expect(opened().isCreating, isFalse);
      expect(openIds(), ['invitation-1']);
      expect(createdCount(), 1);
    });

    test('with the round for an unknown list, no second attempt goes '
        'out', () async {
      server.createInvitation = (_) async {
        announceStatus(onlyWritingStatus);
        return problem(404, 'scope-not-found');
      };

      await open();

      expect(createdCount(), 1);
      expect(opened(), const InviteOpened());
    });
  });

  group('after the server has refused to share', () {
    setUp(() async {
      container.read(syncSchedulerProvider);
      await settle();
      server
        ..requests.clear()
        ..createInvitation = (_) async => problem(403, 'account-may-not-share');
    });

    test('one round brings the status before the sheet tells anything, then '
        'the open invitations follow', () async {
      addOlderInvitation();
      final gate = Completer<void>();
      server.createInvitation = (_) async {
        announceStatus(onlyWritingStatus);
        server.syncGate = gate;
        return problem(403, 'account-may-not-share');
      };
      final sheet = await open();
      expect(sheet.read(), const InvitePreparing());

      gate.complete();
      await settle();

      expect(opened().failure, isNull);
      expect(openIds(), ['older']);
      expect(container.read(accountRightsProvider).mayShare, isFalse);
      expect(roundCount(), 1);
      expect(createdCount(), 1);
    });

    test('the refusal stays the message when the status still allows '
        'it', () async {
      announceStatus(creditsStatus);

      final sheet = await open();

      expect(
        sheet.read(),
        const InviteFailed(
          InviteFailure(InviteStep.create, InviteFailureReason.mayNotShare),
        ),
      );
      expect(roundCount(), 1);
    });

    test('the refusal is the message at once while the server asks to '
        'wait', () async {
      server.createInvitation = (_) async {
        server.requestedWait = const Duration(minutes: 5);
        await container.read(syncSchedulerProvider).syncNow();
        return problem(403, 'account-may-not-share');
      };

      final sheet = await open();

      expect(
        sheet.read(),
        const InviteFailed(
          InviteFailure(InviteStep.create, InviteFailureReason.mayNotShare),
        ),
      );
      expect(roundCount(), 1);
    });

    test('nothing follows when the sheet closes during the round', () async {
      final gate = Completer<void>();
      server.createInvitation = (_) async {
        announceStatus(onlyWritingStatus);
        server.syncGate = gate;
        return problem(403, 'account-may-not-share');
      };
      final sheet = await open();

      await close(sheet);
      gate.complete();
      await settle();

      expect(listedCount(), 0);
    });
  });

  test('someone who no longer owns the list sees only that, and the '
      'invitation is forgotten', () async {
    await open();
    server.listInvitations = (_) async => problem(403, 'not-scope-owner');

    await returnToForeground();

    expect(
      container.read(inviteToListProvider(listId)),
      const InviteFailed(
        InviteFailure(InviteStep.load, InviteFailureReason.notOwner),
      ),
    );
    expect(remembered(), isNull);
  });

  group('an unexpected error', () {
    test('while creating shows a failure, and the retry creates an '
        'invitation', () async {
      rememberedInvitations.failsNextChange = true;

      final sheet = await open();

      expect(
        sheet.read(),
        const InviteFailed(
          InviteFailure(InviteStep.create, InviteFailureReason.failed),
        ),
      );
      invite().retry();
      await settle();
      expect(opened().shownInvitationId, 'invitation-2');
      expect(opened().failure, isNull);
    });

    test('while revoking ends the indicator with a failure, and the '
        'invitation can be revoked again', () async {
      await open();
      rememberedInvitations.failsNextChange = true;

      invite().revoke('invitation-1');
      await settle();

      expect(opened().revokingInvitationId, isNull);
      expect(
        opened().failure,
        const InviteFailure(InviteStep.revoke, InviteFailureReason.failed),
      );
      invite().revoke('invitation-1');
      await settle();
      expect(openIds(), isEmpty);
      expect(remembered(), isNull);
      expect(opened().failure, isNull);
    });

    test('is reported once without the link', () async {
      rememberedInvitations.failsNextChange = true;

      await open();

      final problems = harness.crashReporter.calls.where(
        (call) => call.startsWith('problem'),
      );
      expect(problems, [
        'problem A step of inviting to a list failed unexpectedly',
      ]);
      final log = [
        for (final entry in container.read(talkerProvider).history)
          entry.generateTextMessage(),
      ];
      expect(log.where((text) => text.contains('StateError')), hasLength(1));
      expect(log.join('\n'), isNot(contains('secret-of')));
    });
  });

  group('a late answer is dropped', () {
    late Completer<void> gate;

    setUp(() {
      gate = Completer();
      final createInvitation = server.createInvitation;
      server.createInvitation = (request) async {
        await gate.future;
        return createInvitation(request);
      };
    });

    test('after the sheet has closed', () async {
      final sheet = await open();
      expect(createdCount(), 1);
      await close(sheet);

      gate.complete();
      await settle();

      expect(remembered(), isNull);
      expect(listedCount(), 0);
    });

    test('after the sign-out', () async {
      final sheet = await open();
      expect(createdCount(), 1);
      await container.read(signedInAccountProvider.notifier).signOut();

      gate.complete();
      await settle();

      expect(remembered(), isNull);
      expect(listedCount(), 0);
      expect(sheet.read(), const InvitePreparing());
    });
  });

  test('the end of the session forgets the invitations', () async {
    await open();
    expect(remembered(), isNotNull);

    await container.read(signedInAccountProvider.notifier).signOut();

    expect(container.read(rememberedInvitationsProvider), isEmpty);
  });

  test('neither the log nor the text of a state contains the secret, also '
      'after an unreadable answer', () async {
    final createInvitation = server.createInvitation;
    server.createInvitation = (_) async =>
        jsonResponse({'link': 'https://dev.murmli.de/invite#secret-of-nobody'});
    final sheet = await open();
    final failed = sheet.read();
    server.createInvitation = createInvitation;
    invite().retry();
    await settle();

    final text = [
      for (final entry in container.read(talkerProvider).history)
        entry.generateTextMessage(),
      '$failed',
      '${opened()}',
      '${container.read(rememberedInvitationsProvider)}',
      '${remembered()}',
    ].join('\n');
    expect(remembered()?.link, contains('secret-of-invitation-1'));
    expect(text, contains(invitationsPath));
    expect(text, isNot(contains('secret-of')));
  });
}

class _FailingRememberedInvitations extends RememberedInvitations {
  var failsNextChange = false;

  @override
  void remember(String listId, RememberedInvitation invitation) {
    _failOnce(invitation);
    super.remember(listId, invitation);
  }

  @override
  void forget(String listId) {
    _failOnce(state[listId]);
    super.forget(listId);
  }

  void _failOnce(RememberedInvitation? invitation) {
    if (failsNextChange) {
      failsNextChange = false;
      throw StateError('Cannot change ${invitation?.link}');
    }
  }
}
