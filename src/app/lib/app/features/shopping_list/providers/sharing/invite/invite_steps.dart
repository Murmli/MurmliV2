import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../../core/account_status/account_rights_provider.dart';
import '../../../../../core/account_status/await_stored_account_status.dart';
import '../../../../../core/api/api_client_provider.dart';
import '../../../../../core/lifecycle/app_foreground_provider.dart';
import '../../../../../core/sync/sync_scheduler.dart';
import '../../../../../core/time/clock_provider.dart';
import '../../../models/sharing/invite/invite_failure.dart';
import '../../../models/sharing/invite/invite_state.dart';
import '../../../models/sharing/invite/open_invitation.dart';
import 'invitation_requests.dart';
import 'invite_operations.dart';
import 'remembered_invitations_provider.dart';

/// The steps of inviting to a list, for as long as [isCurrent]. They run one
/// after the other, so a late list of the open invitations never brings a
/// revoked one back. The list next to a failed creation runs beside them and
/// only counts while nothing else has happened.
class InviteSteps {
  InviteSteps(
    this._ref, {
    required this.listId,
    required this.isCurrent,
    required this.readState,
    required this.writeState,
  });

  final Ref _ref;
  final String listId;
  final bool Function() isCurrent;
  final InviteState Function() readState;
  final void Function(InviteState state) writeState;
  late final _requests = InvitationRequests(
    listId: listId,
    apiClient: _ref.read(apiClientProvider),
    clock: _ref.read(appClockProvider),
    isCurrent: isCurrent,
    mayCreate: () => _mayShare,
    runRound: _runRound,
  );
  late final _operations = InviteOperations(_ref, isCurrent, fail);
  var _isCheckQueued = false;

  InviteState get _state => readState();
  set _state(InviteState state) => writeState(state);

  bool get _mayShare => _ref.read(accountRightsProvider).mayShare;

  void enqueuePrepare() => _operations.enqueue(_prepare);

  void enqueueLoad() => _operations.enqueue(() => _load(replacesEnded: true));

  void enqueueCreate() => _operations.enqueue(_create);

  void enqueueRevoke(String invitationId) =>
      _operations.enqueue(() => _revoke(invitationId));

  void enqueueCheck() {
    if (!_isCheckQueued) {
      _isCheckQueued = true;
      _operations.enqueue(_check);
    }
  }

  Future<void> _prepare() => _operations.guard(InviteStep.sync, () async {
    final isSynced = await _ref.read(syncSchedulerProvider).syncScope(listId);
    if (!isCurrent()) {
      return;
    }
    if (!isSynced) {
      _state = const InviteFailed(
        InviteFailure(InviteStep.sync, InviteFailureReason.unanswered),
      );
    } else if (_ref.read(rememberedInvitationsProvider).containsKey(listId)) {
      await _load(replacesEnded: true);
    } else {
      await _create();
    }
  });

  Future<void> _check() => _operations.guard(InviteStep.load, () async {
    _isCheckQueued = false;
    if (_state case final InviteOpened opened) {
      final expiresAt = opened.shownInvitation?.expiresAt;
      if (expiresAt == null ||
          expiresAt.isAfter(_ref.read(appClockProvider).now())) {
        await _load(replacesEnded: true);
      } else {
        await _replaceEnded(opened.without(opened.shownInvitationId!));
      }
    }
  });

  /// Nobody would see an invitation created in the background; the return to
  /// the foreground checks again.
  Future<void> _replaceEnded(InviteOpened opened) async {
    if (_state is InviteOpened && !_ref.read(appForegroundProvider)) {
      return;
    }
    _remembered.forget(listId);
    _state = opened.copyWith(isCreating: true, failure: null);
    await _create();
  }

  /// Without the right to share, now or after the request, it only loads the
  /// open invitations.
  Future<void> _create() => _operations.guard(InviteStep.create, () async {
    if (!_mayShare) {
      await _load(replacesEnded: false);
      return;
    }
    final result = await _requests.create();
    if (result
        case InvitationRequestFailed(
          failure: InviteFailure(reason: InviteFailureReason.mayNotShare),
        )
        when isCurrent()) {
      await _runRound();
    }
    if (!isCurrent()) {
      return;
    }
    switch (result) {
      case InvitationAnswered(value: final invitation):
        _remembered.remember(listId, invitation);
        _state = _state.asOpened.copyWith(
          shownInvitationId: _mayShare ? invitation.invitationId : null,
          isCreating: false,
          failure: null,
        );
        await _load(replacesEnded: false);
      case InvitationRequestFailed(:final failure)
          when failure.reason != InviteFailureReason.notOwner && !_mayShare:
        await _load(replacesEnded: false);
      case InvitationRequestFailed(:final failure):
        fail(failure);
        if (failure.reason != InviteFailureReason.notOwner) {
          // Outside the queue, so a retry does not wait for it.
          unawaited(_loadNextToFailure());
        }
    }
  });

  Future<void> _loadNextToFailure() async {
    final failedState = _state;
    final result = await _requests.load();
    if (isCurrent() &&
        identical(_state, failedState) &&
        result is InvitationAnswered<List<OpenInvitation>>) {
      _state = failedState.withOpenInvitations(result.value);
    }
  }

  /// With [replacesEnded] another invitation follows when the server no longer
  /// lists the remembered one. Not right after creating it: a server that
  /// leaves out new ones would make this go round forever.
  Future<void> _load({required bool replacesEnded}) =>
      _operations.guard(InviteStep.load, () async {
        final result = await _requests.load();
        if (!isCurrent()) {
          return;
        }
        switch (result) {
          case InvitationRequestFailed(:final failure):
            fail(failure);
          case InvitationAnswered(value: final openInvitations):
            final remembered = _ref.read(rememberedInvitationsProvider)[listId];
            final canShow = _mayShare && _isShowing;
            final opened = _state.asOpened.copyWith(
              shownInvitationId: remembered?.invitationId,
              openInvitations: openInvitations,
              failure: null,
            );
            if (opened.shownInvitation case final shown?) {
              _remembered.setValidity(
                listId,
                shown.expiresAt.difference(_ref.read(appClockProvider).now()),
              );
              _state = canShow
                  ? opened
                  : opened.copyWith(shownInvitationId: null);
            } else if (remembered != null && replacesEnded && canShow) {
              await _replaceEnded(opened.without(remembered.invitationId));
            } else {
              _remembered.forget(listId);
              _state = opened.copyWith(shownInvitationId: null);
            }
        }
      });

  Future<void> _revoke(String invitationId) =>
      _operations.guard(InviteStep.revoke, () async {
        final result = await _requests.revoke(invitationId);
        if (!isCurrent()) {
          return;
        }
        if (result case InvitationRequestFailed(:final failure)) {
          fail(failure);
        } else if (_state case final InviteOpened opened) {
          if (_ref.read(rememberedInvitationsProvider)[listId]?.invitationId ==
              invitationId) {
            _remembered.forget(listId);
          }
          _state = opened
              .without(invitationId)
              .copyWith(revokingInvitationId: null);
        }
      });

  void fail(InviteFailure failure) {
    if (failure.reason == InviteFailureReason.notOwner) {
      _remembered.forget(listId);
      // What the device knows about the list is outdated.
      unawaited(_ref.read(syncSchedulerProvider).syncNow());
    }
    _state = _state.failedWith(failure);
  }

  Future<void> _runRound() async {
    await _ref.read(syncSchedulerProvider).syncNow();
    if (isCurrent()) {
      await awaitStoredAccountStatus(_ref.container);
    }
  }

  /// An invitation hidden since the right to share went stays hidden in this
  /// sheet, so that with the right back nothing replaces it on its own.
  bool get _isShowing => switch (_state) {
    InviteOpened(:final shownInvitationId) => shownInvitationId != null,
    _ => true,
  };

  RememberedInvitations get _remembered =>
      _ref.read(rememberedInvitationsProvider.notifier);
}
