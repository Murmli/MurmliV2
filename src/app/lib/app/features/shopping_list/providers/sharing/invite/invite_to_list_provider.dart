import 'dart:async';
import 'dart:ui';

import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../../core/account_status/account_rights_provider.dart';
import '../../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../../core/lifecycle/app_foreground_provider.dart';
import '../../../../../core/sharing/text_sharer_provider.dart';
import '../../../models/sharing/invite/invite_failure.dart';
import '../../../models/sharing/invite/invite_state.dart';
import 'invite_steps.dart';
import 'remembered_invitations_provider.dart';

part 'invite_to_list_provider.g.dart';

/// Shows a valid invitation to a list and the open ones while the sheet is
/// open. While the account may not share, only the open ones, and no step
/// creates any.
@riverpod
class InviteToList extends _$InviteToList {
  late final _steps = InviteSteps(
    ref,
    listId: listId,
    isCurrent: () => _isCurrent,
    readState: () => state,
    writeState: (next) => state = next,
  );
  var _hasAccountChanged = false;

  @override
  InviteState build(String listId) {
    ref
      ..listen(signedInAccountProvider, (_, _) => _hasAccountChanged = true)
      ..listen(appForegroundProvider, (_, isForeground) {
        if (isForeground) {
          _steps.enqueueCheck();
        }
      })
      ..listen(accountRightsProvider.select((rights) => rights.mayShare), (
        _,
        mayShare,
      ) {
        if (!mayShare) {
          state = state.withoutSharing();
          _steps.enqueueCheck();
        }
      });
    _steps.enqueuePrepare();
    return const InvitePreparing();
  }

  /// Repeats what failed: everything, or only the list of open invitations
  /// next to a shown one, because creating again would leave a surplus one.
  void retry() {
    switch (state) {
      case InviteFailed(:final failure) when failure.reason.isRetryable:
        state = const InvitePreparing();
        _steps.enqueuePrepare();
      case final InviteOpened opened
          when opened.failure?.step == InviteStep.load:
        state = opened.copyWith(failure: null);
        _steps.enqueueLoad();
      case _:
    }
  }

  void create() {
    if (state case final InviteOpened opened
        when _mayShare &&
            !opened.isCreating &&
            opened.shownInvitationId == null) {
      state = opened.copyWith(isCreating: true, failure: null);
      _steps.enqueueCreate();
    }
  }

  void revoke(String invitationId) {
    if (state case final InviteOpened opened
        when opened.revokingInvitationId == null) {
      state = opened.copyWith(
        revokingInvitationId: invitationId,
        failure: null,
      );
      _steps.enqueueRevoke(invitationId);
    }
  }

  void expire(String invitationId) {
    if (state case final InviteOpened opened) {
      if (opened.shownInvitationId == invitationId) {
        _steps.enqueueCheck();
      } else {
        state = opened.without(invitationId);
      }
    }
  }

  Future<void> sendLink({Rect? origin}) async {
    if (!_mayShare) {
      return;
    }
    final link = ref.read(rememberedInvitationsProvider)[listId]?.link;
    final share = ref.read(textSharerProvider);
    if (link != null && !await share(link, origin: origin) && _isCurrent) {
      _steps.fail(
        const InviteFailure(InviteStep.share, InviteFailureReason.failed),
      );
    }
  }

  bool get _mayShare => ref.read(accountRightsProvider).mayShare;

  bool get _isCurrent => ref.mounted && !_hasAccountChanged;
}
