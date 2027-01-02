import 'package:app/app/features/shopping_list/models/sharing/invite/invite_failure.dart';
import 'package:app/app/features/shopping_list/models/sharing/join_list_state.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../checks/membership/sharing_attempt.dart';
import '../../device/device_sharing.dart';
import '../../device/simulated_device.dart';
import '../../environment/sharing/sharing_gate.dart';
import '../../recording/membership/membership_operation.dart';
import '../../recording/sync_book.dart';
import '../device_actions.dart';
import '../random_step.dart';
import 'local_list.dart';
import 'random_sharing.dart';
import 'sharing_counts.dart';

typedef _Result = ({
  SharingOutcome outcome,
  String? invitationId,
  String? rememberedInvitationId,
  bool hasFailedToRead,
});

/// What the person does. Whatever that does not need is null.
typedef _Plan = ({
  MembershipOperationKind kind,
  String? listId,
  LocalMember? member,
  String? invitationId,
  String description,
});

/// Lets the people of a run invite, join, leave and hand over lists, as far as
/// their devices offer it.
class SharingActions {
  SharingActions({
    required this._actions,
    required this._book,
    required this._protocol,
    required this._counts,
  });

  final DeviceActions _actions;
  final SyncBook _book;
  final List<String> _protocol;
  final SharingCounts _counts;

  /// By the account, for which the server counts them.
  final _displayNameChangeCounts = <String, int>{};

  /// Over all users, because the entry of a deleted account keeps its name.
  var _displayNameCount = 0;

  /// Null if the device offers nothing. The [origin] starts the line of the
  /// protocol.
  Future<SharingAttempt?> take(
    SimulatedDevice device,
    RandomSharing drawn, {
    required String origin,
  }) async {
    final plan = await _plan(device, drawn);
    if (plan == null) {
      return null;
    }
    if (plan.kind == MembershipOperationKind.changeDisplayName) {
      return changeDisplayName(device, origin: origin);
    }
    final isRepeated = repeatsAfterFailure(drawn);
    final (:request, :round) = pickSharingFault(drawn);
    final line = _protocol.length;
    _protocol.add(
      [
        '$origin: ${plan.description}',
        if (request?.name ?? round?.fault.name case final fault?)
          'fault $fault',
        if (isRepeated) 'tries twice',
      ].join(', '),
    );
    final previousCount = _book.membershipOperations.length;
    final isOffline = device.isOffline;
    final rightsBefore = await device.sharing.readKnownRights();
    final begin = _book.takeTick();
    final roundFault = round == null ? null : device.armedFault.arm(round);
    final (result, requestFault) = await _run(
      device,
      plan,
      fault: request,
      isRepeated: isRepeated,
    );
    final effectiveRoundFault = roundFault?.disarm();
    if (requestFault == null &&
        effectiveRoundFault == null &&
        (request != null || round != null)) {
      _protocol[line] += ' without effect';
    }
    _protocol[line] += ': ${result.outcome.name}';
    final attempt = SharingAttempt(
      deviceName: device.name,
      userName: device.user.name,
      kind: plan.kind,
      outcome: result.outcome,
      operations: _operationsOf(device, since: previousCount),
      listId: plan.listId,
      memberId: plan.member?.memberId,
      invitationId: result.invitationId,
      rememberedInvitationId: result.rememberedInvitationId,
      hasFailedToRead: result.hasFailedToRead,
      requestFault: requestFault,
      roundFault: effectiveRoundFault,
      repeatsAfterFailure: isRepeated,
      isOffline: isOffline,
      begin: begin,
      rightsBefore: rightsBefore,
      rightsAfter: await device.sharing.readKnownRights(),
    );
    _counts.addAttempt(attempt);
    return attempt;
  }

  /// The [origin] starts the line of the protocol.
  Future<SharingAttempt> changeDisplayName(
    SimulatedDevice device, {
    required String origin,
  }) async {
    final user = device.user;
    _displayNameChangeCounts.update(
      user.subject,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    final name = '${user.name} name ${++_displayNameCount}';
    _protocol.add('$origin: change the display name to "$name"');
    final previousCount = _book.membershipOperations.length;
    await device.sharing.changeDisplayName(name);
    final attempt = SharingAttempt(
      deviceName: device.name,
      userName: user.name,
      kind: MembershipOperationKind.changeDisplayName,
      outcome: SharingOutcome.done,
      operations: _operationsOf(device, since: previousCount),
      displayName: name,
    );
    _counts.addAttempt(attempt);
    return attempt;
  }

  List<MembershipOperation> _operationsOf(
    SimulatedDevice device, {
    required int since,
  }) => [
    for (final operation in _book.membershipOperations.skip(since))
      if (operation.deviceName == device.name) operation,
  ];

  Future<_Plan?> _plan(SimulatedDevice device, RandomSharing drawn) async {
    if (device.account == null) {
      return null;
    }
    final lists = await readLocalLists(
      device.database,
      listIds: _actions.listIds,
    );
    final ownedListIds = {
      for (final list in lists)
        if (list.isOwned) list.listId,
    };
    final invitations = [
      for (final operation in _book.membershipOperations)
        if (operation case MembershipOperation(
          kind: MembershipOperationKind.createInvitation,
          :final invitationId?,
          :final scopeId?,
        ))
          (invitationId: invitationId, listId: scopeId),
    ];
    final revocableInvitations = [
      for (final invitation in invitations)
        if (ownedListIds.contains(invitation.listId)) invitation,
    ];
    final kind = pickSharingKind(
      drawn.kind,
      possible: possibleSharingKinds(
        lists: lists,
        hasInvitation: invitations.isNotEmpty,
        hasInvitationToOwnList: revocableInvitations.isNotEmpty,
        isOffline: device.isOffline,
        displayNameChangeCount:
            _displayNameChangeCounts[device.user.subject] ?? 0,
      ),
    );
    switch (kind) {
      case null:
        return null;
      case MembershipOperationKind.changeDisplayName:
        return (
          kind: kind,
          listId: null,
          member: null,
          invitationId: null,
          description: '',
        );
      case MembershipOperationKind.join:
      case MembershipOperationKind.revokeInvitation:
        final isJoin = kind == MembershipOperationKind.join;
        final (:invitationId, :listId) = pickInvitation(
          drawn,
          isJoin ? invitations : revocableInvitations,
        );
        final number =
            1 +
            invitations.indexWhere(
              (invitation) => invitation.invitationId == invitationId,
            );
        return (
          kind: kind,
          listId: listId,
          member: null,
          invitationId: invitationId,
          description:
              '${isJoin ? 'join with' : 'revoke'} invitation $number to '
              '${_actions.listLabel(listId)}',
        );
      case MembershipOperationKind.createInvitation:
      case MembershipOperationKind.removeMember:
      case MembershipOperationKind.leave:
      case MembershipOperationKind.endSharing:
      case MembershipOperationKind.offerOwnership:
      case MembershipOperationKind.withdrawOwnershipOffer:
      case MembershipOperationKind.acceptOwnershipOffer:
      case MembershipOperationKind.declineOwnershipOffer:
        final list = pickTarget(drawn.target, [
          for (final list in lists)
            if (isOfferedFor(kind, list)) list,
        ]);
        final member =
            kind == MembershipOperationKind.removeMember ||
                kind == MembershipOperationKind.offerOwnership
            ? pickTarget(drawn.choice, list.others)
            : null;
        return (
          kind: kind,
          listId: list.listId,
          member: member,
          invitationId: null,
          description: [
            '${kind.name} in ${_actions.listLabel(list.listId)}',
            if (member != null) 'member "${member.name}"',
          ].join(', '),
        );
    }
  }

  Future<(_Result, SharingFault?)> _run(
    SimulatedDevice device,
    _Plan plan, {
    required SharingFault? fault,
    required bool isRepeated,
  }) async {
    final sharing = device.sharing;
    switch (plan.kind) {
      case MembershipOperationKind.createInvitation:
        final outcome = await sharing.invite(
          plan.listId!,
          fault: fault,
          repeatsAfterFailure: isRepeated,
        );
        final failure = outcome.failure;
        return (
          (
            outcome: switch (failure) {
              final failure? => _outcomeOfInvite(failure),
              null when outcome.invitationId == null =>
                SharingOutcome.rightMissing,
              null => SharingOutcome.done,
            },
            invitationId: outcome.invitationId,
            rememberedInvitationId: outcome.rememberedId,
            hasFailedToRead: failure?.step == InviteStep.load,
          ),
          outcome.fault,
        );
      case MembershipOperationKind.revokeInvitation:
        final outcome = await sharing.revoke(
          plan.listId!,
          plan.invitationId!,
          fault: fault,
          repeatsAfterFailure: isRepeated,
        );
        return (
          (
            outcome: switch (outcome.failure) {
              final failure? => _outcomeOfInvite(failure),
              null when !outcome.wasListed =>
                SharingOutcome.invitationNotListed,
              null => SharingOutcome.done,
            },
            invitationId: plan.invitationId,
            rememberedInvitationId: outcome.rememberedId,
            hasFailedToRead: outcome.failure?.step == InviteStep.load,
          ),
          outcome.fault,
        );
      case MembershipOperationKind.join:
        final outcome = await sharing.join(
          plan.invitationId!,
          fault: fault,
          repeatsAfterFailure: isRepeated,
        );
        return (
          (
            outcome: switch (outcome.failure) {
              final failure? => _outcomeOfJoin(failure),
              null when outcome.isListDelayed => SharingOutcome.listDelayed,
              null => SharingOutcome.done,
            },
            invitationId: plan.invitationId,
            rememberedInvitationId: null,
            hasFailedToRead: false,
          ),
          outcome.fault,
        );
      case _:
        final outcome = await sharing.changeMembership(
          plan.listId!,
          _changeOf(plan.kind, member: plan.member),
          fault: fault,
          repeatsAfterFailure: isRepeated,
        );
        return (
          (
            outcome: _outcomeOfChange(outcome.failure),
            invitationId: null,
            rememberedInvitationId: null,
            hasFailedToRead: false,
          ),
          outcome.fault,
        );
    }
  }
}

/// Expects a [member] for the kinds that concern one.
MembershipChange _changeOf(
  MembershipOperationKind kind, {
  required LocalMember? member,
}) => switch (kind) {
  MembershipOperationKind.removeMember => RemoveMember(
    memberId: member!.memberId,
    name: member.name,
  ),
  MembershipOperationKind.offerOwnership => OfferOwnership(
    memberId: member!.memberId,
    name: member.name,
  ),
  MembershipOperationKind.leave => const LeaveList(),
  MembershipOperationKind.endSharing => const EndSharing(),
  MembershipOperationKind.withdrawOwnershipOffer =>
    const WithdrawOwnershipOffer(),
  MembershipOperationKind.acceptOwnershipOffer => const AcceptOwnershipOffer(),
  MembershipOperationKind.declineOwnershipOffer =>
    const DeclineOwnershipOffer(),
  MembershipOperationKind.changeDisplayName ||
  MembershipOperationKind.createInvitation ||
  MembershipOperationKind.revokeInvitation ||
  MembershipOperationKind.join => throw StateError(
    '${kind.name} is no change of the membership',
  ),
};

SharingOutcome _outcomeOfInvite(InviteFailure failure) =>
    failure.step == InviteStep.sync
    ? SharingOutcome.notSynced
    : switch (failure.reason) {
        InviteFailureReason.notOwner => SharingOutcome.notOwner,
        InviteFailureReason.limitReached =>
          SharingOutcome.invitationLimitReached,
        InviteFailureReason.unanswered => SharingOutcome.unanswered,
        InviteFailureReason.failed => SharingOutcome.failed,
        InviteFailureReason.mayNotShare => SharingOutcome.lossUnknown,
        InviteFailureReason.rateLimited => _failAsUnreachable(failure.reason),
      };

SharingOutcome _outcomeOfJoin(JoinListFailureReason failure) =>
    switch (failure) {
      JoinListFailureReason.expired => SharingOutcome.invitationExpired,
      JoinListFailureReason.invalid => SharingOutcome.invitationEnded,
      JoinListFailureReason.unanswered => SharingOutcome.unanswered,
      JoinListFailureReason.failed => SharingOutcome.failed,
      JoinListFailureReason.unsupported ||
      JoinListFailureReason.listFull ||
      JoinListFailureReason.tooManySharedLists ||
      JoinListFailureReason.rateLimited => _failAsUnreachable(failure),
    };

SharingOutcome _outcomeOfChange(Enum? failure) => switch (failure) {
  null => SharingOutcome.done,
  MembershipChangeFailureReason.notSynced => SharingOutcome.notSynced,
  MembershipChangeFailureReason.unanswered => SharingOutcome.unanswered,
  MembershipChangeFailureReason.failed => SharingOutcome.failed,
  MembershipChangeEnd.leftBeforeSync => SharingOutcome.leftBeforeSync,
  MembershipChangeEnd.memberAlreadyGone => SharingOutcome.memberAlreadyGone,
  MembershipChangeEnd.notOwner => SharingOutcome.notOwner,
  MembershipChangeEnd.ownerCannotLeave => SharingOutcome.ownerCannotLeave,
  MembershipChangeEnd.offerGone => SharingOutcome.offerGone,
  MembershipChangeEnd.mayNotTakeOver => SharingOutcome.lossUnknown,
  MembershipRestriction.rightMissing => SharingOutcome.rightMissing,
  _ => _failAsUnreachable(failure),
};

Never _failAsUnreachable(Enum failure) =>
    fail('No operation of a run may end with ${failure.name}');
