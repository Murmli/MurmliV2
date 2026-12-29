import 'dart:async';
import 'dart:ui';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../../core/api/api_client_provider.dart';
import '../../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../../core/lifecycle/app_foreground_provider.dart';
import '../../../../../core/sharing/text_sharer_provider.dart';
import '../../../../../core/sync/sync_scheduler.dart';
import '../../../../../core/time/clock_provider.dart';
import '../../../models/sharing/invite/invite_failure.dart';
import '../../../models/sharing/invite/invite_state.dart';
import '../../../models/sharing/invite/open_invitation.dart';
import 'invitation_requests.dart';
import 'invite_operations.dart';
import 'remembered_invitations_provider.dart';

part 'invite_to_list_provider.g.dart';

/// Shows a valid invitation to a list and the open ones while the sheet is
/// open. The operations run one after the other, so a late list of the open
/// invitations never brings a revoked one back. The list next to a failed
/// creation runs beside them and only counts while nothing else has happened.
@riverpod
class InviteToList extends _$InviteToList {
  late final _requests = InvitationRequests(
    listId: listId,
    apiClient: ref.read(apiClientProvider),
    syncScheduler: ref.read(syncSchedulerProvider),
    clock: ref.read(appClockProvider),
    isCurrent: () => _isCurrent,
  );
  late final _operations = InviteOperations(ref, () => _isCurrent, _fail);
  var _hasAccountChanged = false;
  var _isCheckQueued = false;

  @override
  InviteState build(String listId) {
    ref
      ..listen(signedInAccountProvider, (_, _) => _hasAccountChanged = true)
      ..listen(appForegroundProvider, (_, isForeground) {
        if (isForeground) {
          _queueCheck();
        }
      });
    _operations.enqueue(_prepare);
    return const InvitePreparing();
  }

  /// Repeats what failed: everything, or only the list of open invitations
  /// next to a shown one, because creating again would leave a surplus one.
  void retry() {
    switch (state) {
      case InviteFailed(:final failure) when failure.reason.isRetryable:
        state = const InvitePreparing();
        _operations.enqueue(_prepare);
      case final InviteOpened opened
          when opened.failure?.step == InviteStep.load:
        state = opened.copyWith(failure: null);
        _operations.enqueue(() => _load(replacesEnded: true));
      case _:
    }
  }

  void create() {
    if (state case final InviteOpened opened
        when !opened.isCreating && opened.shownInvitationId == null) {
      state = opened.copyWith(isCreating: true, failure: null);
      _operations.enqueue(_create);
    }
  }

  void revoke(String invitationId) {
    if (state case final InviteOpened opened
        when opened.revokingInvitationId == null) {
      state = opened.copyWith(
        revokingInvitationId: invitationId,
        failure: null,
      );
      _operations.enqueue(() => _revoke(invitationId));
    }
  }

  void expire(String invitationId) {
    if (state case final InviteOpened opened) {
      if (opened.shownInvitationId == invitationId) {
        _queueCheck();
      } else {
        state = opened.without(invitationId);
      }
    }
  }

  Future<void> sendLink({Rect? origin}) async {
    final link = ref.read(rememberedInvitationsProvider)[listId]?.link;
    final share = ref.read(textSharerProvider);
    if (link != null && !await share(link, origin: origin) && _isCurrent) {
      _fail(const InviteFailure(InviteStep.share, InviteFailureReason.failed));
    }
  }

  bool get _isCurrent => ref.mounted && !_hasAccountChanged;

  void _queueCheck() {
    if (!_isCheckQueued) {
      _isCheckQueued = true;
      _operations.enqueue(_check);
    }
  }

  Future<void> _prepare() => _operations.guard(InviteStep.sync, () async {
    final isSynced = await ref.read(syncSchedulerProvider).syncScope(listId);
    if (!_isCurrent) {
      return;
    }
    if (!isSynced) {
      state = const InviteFailed(
        InviteFailure(InviteStep.sync, InviteFailureReason.unanswered),
      );
    } else if (ref.read(rememberedInvitationsProvider).containsKey(listId)) {
      await _load(replacesEnded: true);
    } else {
      await _create();
    }
  });

  Future<void> _check() => _operations.guard(InviteStep.load, () async {
    _isCheckQueued = false;
    if (state case final InviteOpened opened) {
      final expiresAt = opened.shownInvitation?.expiresAt;
      if (expiresAt == null ||
          expiresAt.isAfter(ref.read(appClockProvider).now())) {
        await _load(replacesEnded: true);
      } else {
        await _replaceEnded(opened.without(opened.shownInvitationId!));
      }
    }
  });

  /// Nobody would see an invitation created in the background; the return to
  /// the foreground checks again.
  Future<void> _replaceEnded(InviteOpened opened) async {
    if (state is InviteOpened && !ref.read(appForegroundProvider)) {
      return;
    }
    _remembered.forget(listId);
    state = opened.copyWith(isCreating: true, failure: null);
    await _create();
  }

  Future<void> _create() => _operations.guard(InviteStep.create, () async {
    final result = await _requests.create();
    if (!_isCurrent) {
      return;
    }
    switch (result) {
      case InvitationAnswered(value: final invitation):
        _remembered.remember(listId, invitation);
        state = state.asOpened.copyWith(
          shownInvitationId: invitation.invitationId,
          isCreating: false,
          failure: null,
        );
        await _load(replacesEnded: false);
      case InvitationRequestFailed(:final failure):
        _fail(failure);
        if (failure.reason != InviteFailureReason.notOwner) {
          // Outside the queue, so a retry does not wait for it.
          unawaited(_loadNextToFailure());
        }
    }
  });

  Future<void> _loadNextToFailure() async {
    final failedState = state;
    final result = await _requests.load();
    if (_isCurrent &&
        identical(state, failedState) &&
        result is InvitationAnswered<List<OpenInvitation>>) {
      state = failedState.withOpenInvitations(result.value);
    }
  }

  /// With [replacesEnded] another invitation follows when the server no longer
  /// lists the remembered one. Not right after creating it: a server that
  /// leaves out new ones would make this go round forever.
  Future<void> _load({required bool replacesEnded}) =>
      _operations.guard(InviteStep.load, () async {
        final result = await _requests.load();
        if (!_isCurrent) {
          return;
        }
        switch (result) {
          case InvitationRequestFailed(:final failure):
            _fail(failure);
          case InvitationAnswered(value: final openInvitations):
            final remembered = ref.read(rememberedInvitationsProvider)[listId];
            final opened = state.asOpened.copyWith(
              shownInvitationId: remembered?.invitationId,
              openInvitations: openInvitations,
              failure: null,
            );
            if (opened.shownInvitation case final shown?) {
              _remembered.setValidity(
                listId,
                shown.expiresAt.difference(ref.read(appClockProvider).now()),
              );
              state = opened;
            } else if (remembered != null && replacesEnded) {
              await _replaceEnded(opened.without(remembered.invitationId));
            } else {
              _remembered.forget(listId);
              state = opened.copyWith(shownInvitationId: null);
            }
        }
      });

  Future<void> _revoke(String invitationId) =>
      _operations.guard(InviteStep.revoke, () async {
        final result = await _requests.revoke(invitationId);
        if (!_isCurrent) {
          return;
        }
        if (result case InvitationRequestFailed(:final failure)) {
          _fail(failure);
        } else if (state case final InviteOpened opened) {
          if (opened.shownInvitationId == invitationId) {
            _remembered.forget(listId);
          }
          state = opened
              .without(invitationId)
              .copyWith(revokingInvitationId: null);
        }
      });

  void _fail(InviteFailure failure) {
    if (failure.reason == InviteFailureReason.notOwner) {
      _remembered.forget(listId);
    }
    if (!failure.reason.isRetryable) {
      // What the device knows about the list or the account is outdated.
      unawaited(ref.read(syncSchedulerProvider).syncNow());
    }
    state = state.failedWith(failure);
  }

  RememberedInvitations get _remembered =>
      ref.read(rememberedInvitationsProvider.notifier);
}
