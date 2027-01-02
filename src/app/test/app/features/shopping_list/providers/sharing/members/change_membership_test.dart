import 'dart:async';

import 'package:app/app/core/account_status/account_rights_provider.dart';
import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/remembered_invitation.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change_state.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_entry_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_lists_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/invite/remembered_invitations_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/members/change_membership_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../../helpers/account_statuses.dart';
import '../../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../core/sync/sync_test_setup.dart';
import '../../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock, otherMember;

const _listId = 'list';
const _firstOperationId = 'first-operation';
const _syncPath = '/v1/sync';
const _leavePath = '/v1/scopes/$_listId/leave';
const _endSharingPath = '/v1/scopes/$_listId/end-sharing';
const _removePath = '/v1/scopes/$_listId/members/ben';
const _offerPath = '/v1/scopes/$_listId/ownership-offer';
const _acceptPath = '$_offerPath/accept';
const _declinePath = '$_offerPath/decline';
const _removeBen = RemoveMember(memberId: 'ben', name: 'Ben');
const _offerToBen = OfferOwnership(memberId: 'ben', name: 'Ben');
const _asking = MembershipChangeAsking();
const _syncing = MembershipChangeSyncing();
const _requesting = MembershipChangeRequesting();

Matcher _askingAfter(
  MembershipChangeFailureReason failure, {
  Duration? retryAfter,
}) => equals(MembershipChangeAsking(failure: failure, retryAfter: retryAfter));

void main() {
  late SyncTestHarness harness;
  late ProviderContainer container;
  late FakeInvitationServer server;
  Completer<void>? listsGate;

  Future<void> settle() => pumpEventQueue(times: 200);

  setUp(() async {
    listsGate = null;
    harness = await SyncTestHarness.start(
      dataTypes: const [
        AccountStatusDataType(),
        ShoppingListDataType(),
        ShoppingListItemDataType(),
      ],
      overrides: [
        shoppingListsProvider.overrideWith(
          (ref) => ref
              .watch(shoppingListRepositoryProvider)
              .watchLists()
              .asyncMap((lists) async {
                await listsGate?.future;
                return lists;
              }),
        ),
      ],
    );
    container = harness.container..listen(accountRightsProvider, (_, _) {});
    final list = listBlock(
      _listId,
      'Wocheneinkauf',
      otherMembers: [otherMember('ben', 'Ben')],
    );
    await harness.completeFirstRound(scopes: [list]);
    server = FakeInvitationServer()
      ..scopes = [list]
      ..connect(container);
    container
        .read(rememberedInvitationsProvider.notifier)
        .remember(
          _listId,
          const RememberedInvitation(invitationId: 'invitation', link: 'link'),
        );
    container.read(syncSchedulerProvider);
    await settle();
    server.requests.clear();
  });

  ChangeMembershipProvider providerOf(MembershipChange change) =>
      changeMembershipProvider(
        listId: _listId,
        change: change,
        firstOperationId: _firstOperationId,
      );

  ProviderSubscription<MembershipChangeState> open(MembershipChange change) =>
      container.listen(providerOf(change), (_, _) {});

  ChangeMembership notifierOf(MembershipChange change) =>
      container.read(providerOf(change).notifier);

  Future<void> confirm(MembershipChange change) async {
    notifierOf(change).confirm();
    await settle();
  }

  bool isInvitationRemembered() =>
      container.read(rememberedInvitationsProvider).containsKey(_listId);

  Future<bool> isListStored() async =>
      await container
          .read(shoppingListRepositoryProvider)
          .watchList(_listId)
          .first !=
      null;

  Iterable<String> paths() =>
      server.requests.map((request) => request.uri.path);

  Future<ResponseBody> withoutAnswer(RequestOptions request) async =>
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.connectionError,
      );

  test('an item still being entered reaches the server before the request to '
      'leave, and the list disappears with the round after it', () async {
    final dialog = open(const LeaveList());
    unawaited(
      container
          .read(shoppingItemEntryProvider)
          .submit(listId: _listId, text: 'Apfel'),
    );
    Object? commandsBeforeLeaving;
    final leaveList = server.leaveList;
    server.leaveList = (request) {
      commandsBeforeLeaving = [
        for (final request in server.requests)
          if (request.uri.path == _syncPath)
            ...(request.data as RequestBody)['commands']! as List<Object?>,
      ];
      return leaveList(request);
    };

    notifierOf(const LeaveList()).confirm();
    expect(dialog.read(), _syncing);
    await settle();

    expect(
      commandsBeforeLeaving,
      contains(containsPair('dataType', 'shoppingListItem')),
    );
    expect(dialog.read(), const MembershipChangeDone());
    expect(await isListStored(), isFalse);
    expect(server.operationIdsOf(_leavePath), [_firstOperationId]);
  });

  group('without a successful sync', () {
    setUp(() async {
      await container
          .read(shoppingListRepositoryProvider)
          .renameList(_listId, 'Party');
      server.commandStatus = 'failed';
    });

    test('nothing is requested, and the retry starts with the sync', () async {
      final dialog = open(const LeaveList());

      await confirm(const LeaveList());

      expect(
        dialog.read(),
        _askingAfter(MembershipChangeFailureReason.notSynced),
      );
      expect(server.countOf(_leavePath), 0);
      expect(await isListStored(), isTrue);

      server.commandStatus = 'applied';
      await confirm(const LeaveList());
      expect(dialog.read(), const MembershipChangeDone());
      expect(server.operationIdsOf(_leavePath), [_firstOperationId]);
    });
  });

  group('a dialog closed while the list is being synced', () {
    setUp(
      () => container
          .read(shoppingListRepositoryProvider)
          .renameList(_listId, 'Party'),
    );

    for (final change in const [LeaveList(), EndSharing(), _removeBen]) {
      test('requests nothing for $change', () async {
        final gate = server.syncGate = Completer();
        final dialog = open(change);
        await confirm(change);
        expect(dialog.read(), _syncing);

        notifierOf(change).abandon();
        gate.complete();
        await settle();

        expect(paths().toSet(), {_syncPath});
        expect(isInvitationRemembered(), isTrue);
      });
    }
  });

  group('the operation id', () {
    test('stays the same after no answer and after a server error', () async {
      final leaveList = server.leaveList;
      server.leaveList = withoutAnswer;
      final dialog = open(const LeaveList());
      await confirm(const LeaveList());
      expect(
        dialog.read(),
        _askingAfter(MembershipChangeFailureReason.unanswered),
      );

      server.leaveList = (_) async => ResponseBody.fromString('', 503);
      await confirm(const LeaveList());
      expect(dialog.read(), _askingAfter(MembershipChangeFailureReason.failed));

      server.leaveList = leaveList;
      await confirm(const LeaveList());
      expect(dialog.read(), const MembershipChangeDone());
      expect(
        server.operationIdsOf(_leavePath),
        List.filled(3, _firstOperationId),
      );
    });

    test('is a new one after the server has decided', () async {
      final removeMember = server.removeMember;
      server.removeMember = (_) async => problem(
        429,
        'rate-limited',
        headers: const {
          'retry-after': ['30'],
        },
      );
      final dialog = open(_removeBen);
      await confirm(_removeBen);
      expect(
        dialog.read(),
        _askingAfter(
          MembershipChangeFailureReason.rateLimited,
          retryAfter: const Duration(seconds: 30),
        ),
      );

      server.removeMember = removeMember;
      await confirm(_removeBen);

      final [first, second] = server.operationIdsOf(_removePath);
      expect(first, _firstOperationId);
      expect(second, isNot(_firstOperationId));
    });
  });

  test('a list the server no longer knows for the account counts as left, '
      'after a round', () async {
    server.leaveList = (_) async {
      server.takeList(_listId, removedByOwnAccount: true);
      return problem(404, 'scope-not-found');
    };
    final dialog = open(const LeaveList());

    await confirm(const LeaveList());

    expect(dialog.read(), const MembershipChangeDone());
    expect(paths(), [_leavePath, _syncPath]);
    expect(await isListStored(), isFalse);
  });

  group('after a leave without a final answer', () {
    late Future<ResponseBody> Function(RequestOptions request) leaveList;

    setUp(() => leaveList = server.leaveList);

    Future<ResponseBody> leaveWithoutAnswer(RequestOptions request) async {
      await leaveList(request);
      return withoutAnswer(request);
    }

    for (final (respond, failure) in [
      (withoutAnswer, MembershipChangeFailureReason.unanswered),
      (
        (RequestOptions _) async => ResponseBody.fromString('', 503),
        MembershipChangeFailureReason.failed,
      ),
    ]) {
      test('a round follows, and a list that is still there keeps the '
          'message: ${failure.name}', () async {
        server.leaveList = respond;
        final dialog = open(const LeaveList());

        await confirm(const LeaveList());

        expect(paths(), [_leavePath, _syncPath]);
        expect(dialog.read(), _askingAfter(failure));
      });
    }

    test('the message appears before the round has finished, and a list that '
        'the round takes away ends the change', () async {
      server.leaveList = leaveWithoutAnswer;
      final dialog = open(const LeaveList());
      final gate = server.syncGate = Completer();

      await confirm(const LeaveList());
      expect(
        dialog.read(),
        _askingAfter(MembershipChangeFailureReason.unanswered),
      );
      gate.complete();
      await settle();

      expect(dialog.read(), const MembershipChangeDone());
      expect(await isListStored(), isFalse);
    });

    test('the round also runs when the dialog has closed meanwhile', () async {
      final gate = Completer<void>();
      server.leaveList = (request) async {
        await gate.future;
        return leaveWithoutAnswer(request);
      };
      final dialog = open(const LeaveList());
      await confirm(const LeaveList());

      notifierOf(const LeaveList()).abandon();
      dialog.close();
      gate.complete();
      await settle();

      expect(paths(), [_leavePath, _syncPath]);
      expect(await isListStored(), isFalse);
    });

    test('a retry does not wait for the round, keeps the operation id, and '
        'its late failure does not hide that the list is gone', () async {
      server.leaveList = leaveWithoutAnswer;
      final dialog = open(const LeaveList());
      final syncGate = server.syncGate = Completer();
      await confirm(const LeaveList());
      final retryGate = Completer<void>();
      server.leaveList = (request) async {
        await retryGate.future;
        return withoutAnswer(request);
      };

      await confirm(const LeaveList());
      expect(dialog.read(), _requesting);
      expect(
        server.operationIdsOf(_leavePath),
        List.filled(2, _firstOperationId),
      );
      syncGate.complete();
      await settle();
      expect(dialog.read(), const MembershipChangeDone());
      retryGate.complete();
      await settle();

      expect(dialog.read(), const MembershipChangeDone());
    });
  });

  test('without a round after leaving, the person learns that the list '
      'disappears later', () async {
    final leaveList = server.leaveList;
    server.leaveList = (request) async {
      final answer = await leaveList(request);
      server.scopes = null;
      return answer;
    };
    final dialog = open(const LeaveList());

    await confirm(const LeaveList());

    expect(
      dialog.read(),
      const MembershipChangeEnded(MembershipChangeEnd.leftBeforeSync),
    );
  });

  for (final (change, path) in const [
    (EndSharing(), _endSharingPath),
    (_removeBen, _removePath),
  ]) {
    group('$change', () {
      void answerWith(Future<ResponseBody> Function(RequestOptions) respond) =>
          server
            ..endSharing = respond
            ..removeMember = respond;

      test('forgets the remembered invitation and brings the new members with '
          'a round', () async {
        final dialog = open(change);

        await confirm(change);

        expect(dialog.read(), const MembershipChangeDone());
        expect(isInvitationRemembered(), isFalse);
        expect(paths(), [path, _syncPath]);
        final members = await container
            .read(shoppingListRepositoryProvider)
            .watchMembers(_listId)
            .first;
        expect([for (final member in members) member.isOwn], [true]);
      });

      test('forgets the remembered invitation also without an answer, and a '
          'round follows', () async {
        answerWith(withoutAnswer);
        final dialog = open(change);

        await confirm(change);

        expect(
          dialog.read(),
          _askingAfter(MembershipChangeFailureReason.unanswered),
        );
        expect(isInvitationRemembered(), isFalse);
        expect(paths(), [path, _syncPath]);
      });

      test('gets one more round and exactly one second attempt for an unknown '
          'list', () async {
        answerWith((_) async => problem(404, 'scope-not-found'));
        final dialog = open(change);

        await confirm(change);

        expect(
          dialog.read(),
          _askingAfter(MembershipChangeFailureReason.failed),
        );
        expect(paths(), [path, _syncPath, path]);
        expect(server.operationIdsOf(path).toSet(), hasLength(2));
        expect(isInvitationRemembered(), isTrue);
      });

      test('gets no second attempt when the dialog closes during the round for '
          'an unknown list', () async {
        answerWith((_) async => problem(404, 'scope-not-found'));
        final gate = server.syncGate = Completer();
        open(change);
        await confirm(change);
        expect(paths(), [path, _syncPath]);

        notifierOf(change).abandon();
        gate.complete();
        await settle();

        expect(paths(), [path, _syncPath]);
      });
    });
  }

  group('a list that a round has removed before the stream of the lists '
      'delivers it', () {
    late List<MembershipChangeState> states;

    setUp(() {
      listsGate = Completer();
      states = [];
      container.listen(providerOf(_removeBen), (_, state) => states.add(state));
    });

    Future<void> deliverLists() async {
      listsGate!.complete();
      await settle();
    }

    test('gets no request after the round before it', () async {
      server.takeList(_listId, removedByOwnAccount: false);
      await container
          .read(shoppingListRepositoryProvider)
          .renameList(_listId, 'Party');

      await confirm(_removeBen);

      expect(await isListStored(), isFalse);
      expect(paths().toSet(), {_syncPath});
      expect(states, [_syncing, const MembershipChangeDone()]);
      await deliverLists();
      expect(states, [_syncing, const MembershipChangeDone()]);
    });

    test('gets no second attempt after the round for an unknown '
        'list', () async {
      server.removeMember = (_) async {
        server.takeList(_listId, removedByOwnAccount: false);
        return problem(404, 'scope-not-found');
      };

      await confirm(_removeBen);

      expect(await isListStored(), isFalse);
      expect(states, [_syncing, _requesting, const MembershipChangeDone()]);
      expect(paths(), [_removePath, _syncPath]);
      await deliverLists();
      expect(states, [_syncing, _requesting, const MembershipChangeDone()]);
    });
  });

  for (final (change, method, path, body) in const [
    (_offerToBen, 'PUT', _offerPath, {'memberId': 'ben'}),
    (WithdrawOwnershipOffer(), 'DELETE', _offerPath, null),
    (AcceptOwnershipOffer(), 'POST', _acceptPath, null),
    (DeclineOwnershipOffer(), 'POST', _declinePath, null),
  ]) {
    group('$change', () {
      void answerWith(Future<ResponseBody> Function(RequestOptions) respond) =>
          server
            ..offerOwnership = respond
            ..withdrawOwnershipOffer = respond
            ..acceptOwnershipOffer = respond
            ..declineOwnershipOffer = respond;

      test('sends its request and gets the new state with a round', () async {
        final dialog = open(change);

        await confirm(change);

        expect(dialog.read(), const MembershipChangeDone());
        expect(paths(), [path, _syncPath]);
        final request = server.requests.first;
        expect(request.method, method);
        expect(request.data, body);
        expect(server.operationIdsOf(path), [_firstOperationId]);
      });

      test('gets one more round and exactly one second attempt for an unknown '
          'list', () async {
        answerWith((_) async => problem(404, 'scope-not-found'));
        final dialog = open(change);

        await confirm(change);

        expect(
          dialog.read(),
          _askingAfter(MembershipChangeFailureReason.failed),
        );
        expect(paths(), [path, _syncPath, path]);
      });
    });
  }

  for (final change in const [
    _offerToBen,
    WithdrawOwnershipOffer(),
    DeclineOwnershipOffer(),
  ]) {
    test('$change keeps the remembered invitation', () async {
      open(change);

      await confirm(change);

      expect(isInvitationRemembered(), isTrue);
    });
  }

  group('after a round', () {
    setUp(() => container.listen(openedShoppingListProvider, (_, _) {}));

    Future<void> syncNow() async {
      await container.read(syncSchedulerProvider).syncNow();
      await settle();
    }

    test('the remembered invitation is forgotten once the list belongs to '
        'someone else', () async {
      server.scopes = [
        listBlock(
          _listId,
          'Wocheneinkauf',
          ownRole: 'member',
          otherMembers: [otherMember('ben', 'Ben', role: 'owner')],
        ),
      ];

      await syncNow();

      expect(isInvitationRemembered(), isFalse);
    });

    test('the remembered invitation stays while the list is still '
        'owned', () async {
      await syncNow();

      expect(isInvitationRemembered(), isTrue);
    });
  });

  for (final (change, status, type, end) in const [
    (
      _removeBen,
      404,
      'member-not-found',
      MembershipChangeEnd.memberAlreadyGone,
    ),
    (_removeBen, 403, 'not-scope-owner', MembershipChangeEnd.notOwner),
    (EndSharing(), 403, 'not-scope-owner', MembershipChangeEnd.notOwner),
    (
      LeaveList(),
      409,
      'owner-cannot-leave',
      MembershipChangeEnd.ownerCannotLeave,
    ),
    (
      _offerToBen,
      409,
      'membership-limit-reached',
      MembershipChangeEnd.tooManySharedLists,
    ),
    (
      AcceptOwnershipOffer(),
      404,
      'ownership-offer-not-found',
      MembershipChangeEnd.offerGone,
    ),
    (
      AcceptOwnershipOffer(),
      403,
      'account-may-not-take-over-ownership',
      MembershipChangeEnd.mayNotTakeOver,
    ),
    (
      AcceptOwnershipOffer(),
      409,
      'owned-scope-limit-reached',
      MembershipChangeEnd.tooManyOwnLists,
    ),
  ]) {
    test('$type for $change ends with its own message and a round', () async {
      Future<ResponseBody> reject(RequestOptions _) async =>
          problem(status, type);
      server
        ..leaveList = reject
        ..endSharing = reject
        ..removeMember = reject
        ..offerOwnership = reject
        ..acceptOwnershipOffer = reject;
      final dialog = open(change);

      await confirm(change);

      expect(dialog.read(), MembershipChangeEnded(end));
      expect(paths().last, _syncPath);
      expect(paths(), hasLength(2));
    });
  }

  group('after the server has refused to hand over the list', () {
    const change = AcceptOwnershipOffer();
    late Completer<void> gate;

    setUp(() {
      gate = Completer();
      server.acceptOwnershipOffer = (_) async {
        server
          ..accountStatus = (
            scopeId: personalScopeId,
            status: onlyWritingStatus,
          )
          ..syncGate = gate;
        return problem(403, 'account-may-not-take-over-ownership');
      };
    });

    test('one round brings the status that explains it', () async {
      final dialog = open(change);
      await confirm(change);
      expect(dialog.read(), _requesting);

      gate.complete();
      await settle();

      expect(dialog.read(), const MembershipChangeRestricted());
      expect(
        container.read(accountRightsProvider).mayTakeOverOwnership,
        isFalse,
      );
      expect(paths(), [_acceptPath, _syncPath]);
    });

    test('the refusal is the message at once while the server asks to '
        'wait', () async {
      server.acceptOwnershipOffer = (_) async {
        server.requestedWait = const Duration(minutes: 5);
        await container.read(syncSchedulerProvider).syncNow();
        return problem(403, 'account-may-not-take-over-ownership');
      };
      final dialog = open(change);

      await confirm(change);

      expect(
        dialog.read(),
        const MembershipChangeEnded(MembershipChangeEnd.mayNotTakeOver),
      );
      expect(paths(), [_acceptPath, _syncPath]);
    });

    test('nothing is told any more when the account changes during the '
        'round', () async {
      final dialog = open(change);
      await confirm(change);

      await container.read(signedInAccountProvider.notifier).signOut();
      gate.complete();
      await settle();

      expect(dialog.read(), _requesting);
    });
  });

  group('an answer after the dialog has closed', () {
    late Completer<void> gate;

    setUp(() {
      gate = Completer();
      final leaveList = server.leaveList;
      server.leaveList = (request) async {
        await gate.future;
        return leaveList(request);
      };
    });

    test('changes no state, but a successful leave still gets its '
        'round', () async {
      final states = <MembershipChangeState>[];
      final dialog = container.listen(
        providerOf(const LeaveList()),
        (_, state) => states.add(state),
      );
      await confirm(const LeaveList());

      notifierOf(const LeaveList()).abandon();
      dialog.close();
      await settle();
      gate.complete();
      await settle();

      expect(states, [_syncing, _requesting]);
      expect(paths(), [_leavePath, _syncPath]);
      expect(await isListStored(), isFalse);
    });

    test('is dropped after a sign-out', () async {
      final dialog = open(const LeaveList());
      await confirm(const LeaveList());

      container.read(signedInAccountProvider.notifier).state = null;
      gate.complete();
      await settle();

      expect(dialog.read(), _requesting);
    });
  });

  test('confirming twice requests once', () async {
    final dialog = open(const EndSharing());
    expect(dialog.read(), _asking);

    notifierOf(const EndSharing()).confirm();
    await confirm(const EndSharing());

    expect(server.countOf(_endSharingPath), 1);
  });
}
