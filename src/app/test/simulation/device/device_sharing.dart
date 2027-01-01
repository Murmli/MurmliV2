import 'dart:async';

import 'package:app/app/core/account_profile/display_name_change_result.dart';
import 'package:app/app/core/account_profile/known_account_profile_provider.dart';
import 'package:app/app/core/account_status/await_stored_account_status.dart';
import 'package:app/app/core/account_status/synced_account_status_provider.dart';
import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/identifiers/new_uuid.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/invite_failure.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/invite_state.dart';
import 'package:app/app/features/shopping_list/models/sharing/join_list_state.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change_state.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/invite/invite_to_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/invite/remembered_invitations_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/join_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/members/change_membership_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/pending_invitation_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show ProviderListenable;

import '../environment/sharing/sharing_gate.dart';
import '../recording/account_access/account_access_history.dart';
import 'simulated_device.dart';

/// Without a [failure] the operation succeeded. The [fault] is the one that
/// took effect. The same holds for the other outcomes.
///
/// The [invitationId] is the invitation the app shows at the end, which also
/// exists next to a failure to list it. Without either the app shows only the
/// open invitations, as it does for an account that may not share. The
/// [rememberedId] is the one the device remembered before.
typedef InviteOutcome = ({
  String? invitationId,
  String? rememberedId,
  InviteFailure? failure,
  SharingFault? fault,
});

/// Nothing was requested unless the invitation [wasListed], because the app
/// offers to revoke only what it lists. The [rememberedId] is the invitation
/// the device remembered before.
typedef RevokeOutcome = ({
  bool wasListed,
  String? rememberedId,
  InviteFailure? failure,
  SharingFault? fault,
});

/// If the list [isListDelayed], the account is a member, but the round after
/// joining did not bring the list.
typedef JoinOutcome = ({
  bool isListDelayed,
  JoinListFailureReason? failure,
  SharingFault? fault,
});

/// The [failure] is a [MembershipChangeFailureReason], after which the app asks
/// again, or a [MembershipChangeEnd] or [MembershipRestriction], after which it
/// does not.
typedef MembershipOutcome = ({Enum? failure, SharingFault? fault});

/// Stands for [MembershipChangeRestricted], which names no reason.
enum MembershipRestriction { rightMissing }

/// Shares lists through the providers behind the sheets and dialogs of the app.
/// An operation leaves the device at rest. Its fault meets the first request
/// that changes something. With `repeatsAfterFailure` the person tries once
/// more in the same sheet or dialog, if the app offers it.
///
/// No operation may run while a round of the device is held.
class DeviceSharing {
  DeviceSharing(this._device);

  final SimulatedDevice _device;

  /// Also confirms the name, without which nobody may join.
  Future<void> changeDisplayName(String name) async {
    final result = await _device.perform(
      (container) => container
          .read(knownAccountProfileProvider.notifier)
          .changeDisplayName(name),
    );
    if (result is! DisplayNameChanged) {
      fail(
        '${_device.name}: changing the display name ended with '
        '${result.runtimeType}',
      );
    }
    await _device.settle();
  }

  /// What the database says the account may do, null while that is unknown.
  /// Waits until the providers of the app, which can lag behind, hold the same.
  Future<AccountAccess?> readKnownRights() =>
      _device.perform((container) async {
        await awaitStoredAccountStatus(container);
        final status = await readStoredAccountStatus(container);
        return status == null
            ? null
            : (
                mayWrite: status.mayWrite,
                mayShare: status.mayShare,
                mayTakeOverOwnership: status.mayTakeOverOwnership,
              );
      });

  Future<List<ShoppingListMember>> readMembers(String listId) =>
      _device.perform(
        (container) => container
            .read(shoppingListRepositoryProvider)
            .watchMembers(listId)
            .first,
      );

  Future<InviteOutcome> invite(
    String listId, {
    SharingFault? fault,
    bool repeatsAfterFailure = false,
  }) async {
    final rememberedId = await _readRememberedId(listId);
    final (state, effective) = await _operate(
      fault,
      (container) =>
          _follow(container, inviteToListProvider(listId), (states) async {
            final state = await states.until(_isPrepared);
            if (!repeatsAfterFailure || !_isRetryable(state)) {
              return state;
            }
            _retryPreparation(container, listId);
            return states.until(_isPrepared);
          }),
    );
    return (
      invitationId: state.asOpened.shownInvitationId,
      rememberedId: rememberedId,
      failure: _failureOf(state),
      fault: effective,
    );
  }

  /// Opening the sheet also creates an invitation if the device remembers none.
  /// That request then meets the [fault].
  Future<RevokeOutcome> revoke(
    String listId,
    String invitationId, {
    SharingFault? fault,
    bool repeatsAfterFailure = false,
  }) async {
    final rememberedId = await _readRememberedId(listId);
    final (outcome, effective) = await _operate(
      fault,
      (container) =>
          _follow(container, inviteToListProvider(listId), (states) async {
            final sheet = container.read(inviteToListProvider(listId).notifier);
            bool isListed(InviteState state) => state.asOpened.openInvitations
                .any((invitation) => invitation.invitationId == invitationId);

            var mayRepeat = repeatsAfterFailure;
            var state = await states.until(_isPrepared);
            if (!isListed(state) && mayRepeat && _isRetryable(state)) {
              mayRepeat = false;
              _retryPreparation(container, listId);
              state = await states.until(_isPrepared);
            }
            if (!isListed(state)) {
              return (wasListed: false, failure: _failureOf(state));
            }
            sheet.revoke(invitationId);
            state = await states.until(_isRevocationOver);
            if (mayRepeat && _isRetryable(state)) {
              sheet.revoke(invitationId);
              state = await states.until(_isRevocationOver);
            }
            return (wasListed: true, failure: _failureOf(state));
          }),
    );
    return (
      wasListed: outcome.wasListed,
      rememberedId: rememberedId,
      failure: outcome.failure,
      fault: effective,
    );
  }

  /// The [invitationId] is that of any device of the run.
  Future<JoinOutcome> join(
    String invitationId, {
    SharingFault? fault,
    bool repeatsAfterFailure = false,
  }) async {
    final (state, effective) = await _operate(fault, (container) async {
      final link = container
          .read(appEndpointsProvider)
          .invitationLinks
          .replace(
            path: '/invite',
            fragment: _device.invitationSecrets.secretOf(invitationId),
          );
      if (!container
          .read(pendingInvitationProvider.notifier)
          .receive('$link')) {
        fail(
          '${_device.name}: the app does not accept the link of the invitation '
          '$invitationId',
        );
      }
      return _follow(container, joinListProvider, (states) async {
        final page = container.read(joinListProvider.notifier);
        // A member who joins again sees no preview.
        Future<JoinListState> untilJoined() async {
          final state = await states.until(
            (state) =>
                _isJoinOver(state) ||
                state is JoinListPreview && !state.isJoining,
          );
          if (state is! JoinListPreview) {
            return state;
          }
          page.join();
          return states.until(_isJoinOver);
        }

        try {
          final state = await untilJoined();
          if (repeatsAfterFailure &&
              state is JoinListFailed &&
              state.reason.isRetryable) {
            page.retry();
            return await untilJoined();
          }
          return state;
        } finally {
          page.close();
        }
      });
    });
    return (
      isListDelayed: state is JoinListJoined,
      failure: state is JoinListFailed ? state.reason : null,
      fault: effective,
    );
  }

  Future<MembershipOutcome> changeMembership(
    String listId,
    MembershipChange change, {
    SharingFault? fault,
    bool repeatsAfterFailure = false,
  }) async {
    final (state, effective) = await _operate(fault, (container) {
      final provider = changeMembershipProvider(
        listId: listId,
        change: change,
        firstOperationId: newUuid(),
      );
      return _follow(container, provider, (states) async {
        final dialog = container.read(provider.notifier)..confirm();
        var state = await states.until(_isChangeOver);
        if (!repeatsAfterFailure || state is! MembershipChangeAsking) {
          return state;
        }
        // The app starts a round next to the question. Its order to the second
        // request would be unknown, and it may already take the list away.
        await _device.settle();
        state = await states.until(_isChangeOver);
        if (state is! MembershipChangeAsking) {
          return state;
        }
        dialog.confirm();
        return states.until(_isChangeOver);
      });
    });
    return (
      failure: switch (state) {
        MembershipChangeAsking(:final failure) => failure,
        MembershipChangeEnded(:final end) => end,
        MembershipChangeRestricted() => MembershipRestriction.rightMissing,
        _ => null,
      },
      fault: effective,
    );
  }

  Future<String?> _readRememberedId(String listId) => _device.perform(
    (container) async =>
        container.read(rememberedInvitationsProvider)[listId]?.invitationId,
  );

  Future<(T, SharingFault?)> _operate<T>(
    SharingFault? fault,
    Future<T> Function(ProviderContainer container) operation,
  ) async {
    final gate = _device.sharingGate;
    if (fault != null) {
      gate.arm(fault);
    }
    final T result;
    final SharingFault? effective;
    try {
      result = await _device.perform(operation);
    } finally {
      effective = gate.disarm();
    }
    await _device.settle();
    return (result, effective);
  }
}

/// Like the button of the sheet, which depends on what failed.
void _retryPreparation(ProviderContainer container, String listId) {
  final provider = inviteToListProvider(listId);
  final sheet = container.read(provider.notifier);
  if (container.read(provider) case InviteOpened(
    failure: InviteFailure(step: InviteStep.create),
  )) {
    sheet.create();
  } else {
    sheet.retry();
  }
}

/// Whether the sheet shows an invitation or why it cannot. Right after its
/// creation the list of the server still lacks the invitation.
bool _isPrepared(InviteState state) => switch (state) {
  InvitePreparing() => false,
  InviteFailed() => true,
  InviteOpened(
    :final isCreating,
    :final shownInvitationId,
    :final shownInvitation,
    :final failure,
  ) =>
    !isCreating &&
        (failure != null ||
            shownInvitation != null ||
            shownInvitationId == null),
};

bool _isRevocationOver(InviteState state) =>
    state.asOpened.revokingInvitationId == null;

bool _isRetryable(InviteState state) =>
    _failureOf(state)?.reason.isRetryable ?? false;

InviteFailure? _failureOf(InviteState state) => switch (state) {
  InvitePreparing() => null,
  InviteFailed(:final failure) => failure,
  InviteOpened(:final failure) => failure,
};

bool _isJoinOver(JoinListState state) => switch (state) {
  JoinListLoading() || JoinListPreview() => false,
  JoinListJoined(:final isListDelayed) => isListDelayed,
  JoinListOpened() || JoinListFailed() => true,
};

bool _isChangeOver(MembershipChangeState state) =>
    state is! MembershipChangeSyncing && state is! MembershipChangeRequesting;

/// Keeps [provider] alive while [body] runs, like the sheet or dialog that
/// shows it.
Future<T> _follow<S, T>(
  ProviderContainer container,
  ProviderListenable<S> provider,
  Future<T> Function(_States<S> states) body,
) async {
  final states = _States<S>();
  final subscription = container.listen(
    provider,
    (_, state) => states._add(state),
    fireImmediately: true,
  );
  try {
    return await body(states);
  } finally {
    subscription.close();
  }
}

/// The states of a provider. Whoever awaits one goes on after its listeners, in
/// which a notifier must not change its state.
class _States<S> {
  late S _latest;
  void Function()? _onState;

  void _add(S state) {
    _latest = state;
    _onState?.call();
  }

  Future<S> until(bool Function(S state) isEnd) {
    final end = Completer<S>();
    void check() {
      if (isEnd(_latest)) {
        _onState = null;
        end.complete(_latest);
      }
    }

    _onState = check;
    check();
    return end.future;
  }
}
