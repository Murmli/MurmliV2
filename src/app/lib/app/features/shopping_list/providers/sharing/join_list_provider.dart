import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/account_profile/account_profile_provider.dart';
import '../../../../core/account_profile/known_account_profile_provider.dart';
import '../../../../core/api/api_client_provider.dart';
import '../../../../core/api/problems/api_failure.dart';
import '../../../../core/api/requests/api_request_result.dart';
import '../../../../core/api/requests/post_api_request.dart';
import '../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../core/sync/sync_scheduler.dart';
import '../../models/sharing/join_list_state.dart';
import '../lists/opened_shopping_list_provider.dart';
import '../lists/shopping_list_repository_provider.dart';
import 'pending_invitation_provider.dart';

part 'join_list_provider.g.dart';

const _shoppingListKind = 'shoppingList';

/// Leads from the pending invitation to the opened list.
@riverpod
class JoinList extends _$JoinList {
  /// Identifies the invitation being worked on. An answer that arrives after
  /// it changed belongs to an abandoned one.
  Object? _attempt;
  var _isWaitingForName = false;
  var _isJoinDecided = false;

  @override
  JoinListState build() {
    ref
      ..listen(signedInAccountProvider, (_, account) {
        if (account == null) {
          _abandon();
        }
      })
      ..listen(
        pendingInvitationProvider.select((invitation) => invitation?.secret),
        (_, secret) {
          if (secret != null) {
            state = const JoinListLoading();
            _begin();
          }
        },
      )
      ..listen(
        knownAccountProfileProvider.select(
          (profile) => profile?.displayNameConfirmed ?? false,
        ),
        (_, isConfirmed) {
          if (isConfirmed && _isWaitingForName) {
            state = const JoinListLoading();
            _begin();
          }
        },
      )
      ..listen(
        openedShoppingListProvider.select((opened) => opened.listId),
        (_, _) => _finishOnceOpened(),
      );
    if (ref.read(pendingInvitationProvider) == null) {
      return const JoinListFailed(JoinListFailureReason.invalid);
    }
    _begin();
    return const JoinListLoading();
  }

  void join() {
    if (state case final JoinListPreview preview
        when !preview.isJoining && _attempt != null) {
      state = preview.copyWith(isJoining: true);
      _isJoinDecided = true;
      unawaited(_sendJoin());
    }
  }

  void retry() {
    if (state case JoinListFailed(:final reason)
        when reason.isRetryable && _attempt != null) {
      state = const JoinListLoading();
      if (_isJoinDecided) {
        unawaited(_sendJoin());
      } else {
        _begin();
      }
    }
  }

  /// The page may still be animating out, and an answer must not bring the
  /// person back.
  void close() {
    _abandon();
    ref.read(pendingInvitationProvider.notifier).clear();
  }

  void _abandon() {
    _attempt = null;
    _isWaitingForName = false;
  }

  bool _isCurrent(Object? attempt) =>
      ref.mounted && attempt != null && identical(attempt, _attempt);

  /// Does not touch the state before the first await, because it also runs
  /// during [build].
  void _begin() {
    _attempt = Object();
    _isJoinDecided = false;
    final profile = ref.read(knownAccountProfileProvider);
    _isWaitingForName = !(profile?.displayNameConfirmed ?? false);
    unawaited(_isWaitingForName ? _awaitName() : _loadPreview());
  }

  /// The other members see the name, so nobody joins without a confirmed one.
  Future<void> _awaitName() async {
    final attempt = _attempt;
    await ref.read(syncSchedulerProvider).syncNow();
    if (!_isCurrent(attempt)) {
      return;
    }
    final stored = await ref.read(storedAccountProfileReaderProvider)();
    if (_isCurrent(attempt) && !(stored?.displayNameConfirmed ?? false)) {
      state = const JoinListFailed(JoinListFailureReason.unanswered);
    }
  }

  Future<void> _loadPreview() async {
    final attempt = _attempt;
    final invitation = ref.read(pendingInvitationProvider)!;
    final result = await postApiRequest(
      ref.read(apiClientProvider),
      '/v1/invitations/preview',
      data: {'secret': invitation.secret},
    );
    if (!_isCurrent(attempt)) {
      return;
    }
    switch (result) {
      case ApiAnswered(body: {'kind': final String kind})
          when kind != _shoppingListKind:
        _fail(JoinListFailureReason.unsupported);
      case ApiAnswered(body: {'kind': _shoppingListKind, 'isMember': true}):
        // Only joining tells the id of the list. It changes nothing for a
        // member.
        _isJoinDecided = true;
        await _sendJoin();
      case ApiAnswered(
        body: {
          'kind': _shoppingListKind,
          'label': final String listName,
          'ownerName': final String ownerName,
          'isMember': false,
        },
      ):
        state = JoinListPreview(listName: listName, ownerName: ownerName);
      case ApiAnswered():
        _fail(JoinListFailureReason.failed);
      case ApiRequestFailed(:final failure):
        _failWith(failure);
    }
  }

  Future<void> _sendJoin() async {
    final attempt = _attempt;
    final invitations = ref.read(pendingInvitationProvider.notifier);
    final syncScheduler = ref.read(syncSchedulerProvider);
    final invitation = ref.read(pendingInvitationProvider)!;
    final result = await postApiRequest(
      ref.read(apiClientProvider),
      '/v1/invitations/join',
      data: {'secret': invitation.secret},
      headers: {operationIdHeader: invitation.operationId},
    );
    if (result case ApiRequestFailed(:final failure) when _isFinal(failure)) {
      invitations.replaceOperationId(invitation.operationId);
    }
    if (!_isCurrent(attempt)) {
      if (result is ApiAnswered) {
        unawaited(syncScheduler.syncNow());
      }
      return;
    }
    switch (result) {
      case ApiAnswered(body: {'scopeId': final String listId}):
        await _awaitList(listId);
      case ApiAnswered():
        _fail(JoinListFailureReason.failed);
      case ApiRequestFailed(:final failure):
        _failWith(failure);
    }
  }

  Future<void> _awaitList(String listId) async {
    final attempt = _attempt;
    final joined = state = JoinListJoined(listId: listId);
    ref.read(pendingInvitationProvider.notifier).clear();
    ref.read(openedShoppingListProvider.notifier).openWhenAvailable(listId);
    _finishOnceOpened();
    await ref.read(syncSchedulerProvider).syncNow();
    if (!_isCurrent(attempt) || state != joined) {
      return;
    }
    final lists = ref.read(shoppingListRepositoryProvider);
    final storedList = await lists.watchList(listId).first;
    if (_isCurrent(attempt) && state == joined && storedList == null) {
      state = joined.copyWith(isListDelayed: true);
    }
  }

  void _finishOnceOpened() {
    if (state case JoinListJoined(:final listId)
        when _attempt != null &&
            ref.read(openedShoppingListProvider).listId == listId) {
      state = const JoinListOpened();
    }
  }

  void _failWith(ApiFailure failure) => _fail(switch (failure) {
    ApiUnanswered() => JoinListFailureReason.unanswered,
    ApiUnexpectedResponse() => JoinListFailureReason.failed,
    ApiRejection(:final type) => switch (type) {
      'invitation-expired' => JoinListFailureReason.expired,
      'invitation-not-found' ||
      'invalid-request' => JoinListFailureReason.invalid,
      'scope-full' => JoinListFailureReason.listFull,
      'membership-limit-reached' => JoinListFailureReason.tooManySharedLists,
      'rate-limited' => JoinListFailureReason.rateLimited,
      _ => JoinListFailureReason.failed,
    },
  }, retryAfter: failure is ApiRejection ? failure.retryAfter : null);

  void _fail(JoinListFailureReason reason, {Duration? retryAfter}) {
    state = JoinListFailed(reason, retryAfter: retryAfter);
    if (!reason.isRetryable) {
      ref.read(pendingInvitationProvider.notifier).clear();
    }
  }
}

/// Whether the server has decided on the operation with a 4xx.
bool _isFinal(ApiFailure failure) => switch (failure) {
  ApiRejection() => true,
  ApiUnexpectedResponse(:final statusCode?) =>
    statusCode >= 400 && statusCode < 500,
  ApiUnexpectedResponse() || ApiUnanswered() => false,
};
