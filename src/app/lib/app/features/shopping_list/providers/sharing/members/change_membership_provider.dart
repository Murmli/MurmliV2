import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../../core/account_status/account_rights_provider.dart';
import '../../../../../core/account_status/await_stored_account_status.dart';
import '../../../../../core/api/api_client_provider.dart';
import '../../../../../core/api/problems/api_failure.dart';
import '../../../../../core/api/requests/api_request_result.dart';
import '../../../../../core/api/requests/send_api_request.dart';
import '../../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../../core/identifiers/new_uuid.dart';
import '../../../../../core/sync/sync_scheduler.dart';
import '../../../models/sharing/members/membership_change.dart';
import '../../../models/sharing/members/membership_change_state.dart';
import '../../lists/ready_shopping_lists_provider.dart';
import '../../lists/shopping_list_repository_provider.dart';
import '../invite/remembered_invitations_provider.dart';

part 'change_membership_provider.g.dart';

/// Carries out one change while its dialog is open. The dialog passes a new
/// [firstOperationId], so it never shares its state with a dialog for the same
/// change that is still closing. Once the list is gone from the device, nothing
/// is left to change, whatever became of the request.
@riverpod
class ChangeMembership extends _$ChangeMembership {
  late var _operationId = firstOperationId;
  var _isAbandoned = false;

  @override
  MembershipChangeState build({
    required String listId,
    required MembershipChange change,
    required String firstOperationId,
  }) {
    ref.listen(
      signedInAccountProvider.select((account) => account?.id),
      (_, _) => abandon(),
    );
    ref.listen(readyShoppingListsProvider, (_, lists) {
      if (_isCurrent &&
          lists != null &&
          !lists.any((list) => list.id == listId)) {
        _endWithoutList();
      }
    });
    return const MembershipChangeAsking();
  }

  void confirm() {
    if (state is MembershipChangeAsking && !_isAbandoned) {
      state = const MembershipChangeSyncing();
      unawaited(_carryOut());
    }
  }

  /// The dialog may still be animating out: nothing is requested any more and
  /// no answer is shown.
  void abandon() => _isAbandoned = true;

  bool get _isCurrent => ref.mounted && !_isAbandoned;

  void _endWithoutList() {
    abandon();
    state = const MembershipChangeDone();
  }

  // The stream of the lists delivers only after the round has completed.
  Future<bool> _isListGone() async {
    final lists = ref.read(shoppingListRepositoryProvider);
    return await lists.watchList(listId).first == null;
  }

  Future<bool> _canRequest() async {
    if (!_isCurrent) {
      return false;
    }
    final isListGone = await _isListGone();
    if (!_isCurrent) {
      return false;
    }
    if (isListGone) {
      _endWithoutList();
    }
    return !isListGone;
  }

  Future<void> _carryOut() async {
    final syncScheduler = ref.read(syncSchedulerProvider);
    final invitations = ref.read(rememberedInvitationsProvider.notifier);
    final isSynced = await syncScheduler.syncScope(listId);
    if (!_isCurrent) {
      return;
    }
    if (!isSynced) {
      state = const MembershipChangeAsking(
        failure: MembershipChangeFailureReason.notSynced,
      );
      return;
    }
    if (!await _canRequest()) {
      return;
    }
    state = const MembershipChangeRequesting();
    var result = await _send();
    if (change is! LeaveList && _isRejectedAs(result, 'scope-not-found')) {
      await syncScheduler.syncNow();
      if (!await _canRequest()) {
        return;
      }
      result = await _send();
    }
    if ((change is EndSharing || change is RemoveMember) &&
        _mayHaveSucceeded(result)) {
      invitations.forget(listId);
    }
    final end = _endOf(result);
    final isDone =
        result is ApiAnswered ||
        change is LeaveList && _isRejectedAs(result, 'scope-not-found');
    // Also for a closed dialog: the device learns the new state only from it.
    final round = isDone || end != null || _mayHaveSucceeded(result)
        ? syncScheduler.syncNow()
        : null;
    if (!_isCurrent) {
      return;
    }
    if (isDone) {
      await round;
      await _finish();
    } else if (end == MembershipChangeEnd.mayNotTakeOver) {
      await round;
      await _explainRefusal();
    } else if (end != null) {
      state = MembershipChangeEnded(end);
    } else if (result case ApiRequestFailed(:final failure)) {
      state = _askAgainAfter(failure);
    }
  }

  Future<ApiRequestResult> _send() async {
    final (method, path, data) = switch (change) {
      LeaveList() => ('POST', 'leave', null),
      EndSharing() => ('POST', 'end-sharing', null),
      RemoveMember(:final memberId) => ('DELETE', 'members/$memberId', null),
      OfferOwnership(:final memberId) => (
        'PUT',
        'ownership-offer',
        {'memberId': memberId},
      ),
      WithdrawOwnershipOffer() => ('DELETE', 'ownership-offer', null),
      AcceptOwnershipOffer() => ('POST', 'ownership-offer/accept', null),
      DeclineOwnershipOffer() => ('POST', 'ownership-offer/decline', null),
    };
    final result = await sendApiRequest(
      ref.read(apiClientProvider),
      '/v1/scopes/$listId/$path',
      method: method,
      data: data,
      headers: {operationIdHeader: _operationId},
    );
    if (result case ApiRequestFailed(:final failure) when failure.isFinal) {
      _operationId = newUuid();
    }
    return result;
  }

  Future<void> _explainRefusal() async {
    if (!_isCurrent) {
      return;
    }
    await awaitStoredAccountStatus(ref.container);
    if (!_isCurrent) {
      return;
    }
    state = ref.read(accountRightsProvider).mayTakeOverOwnership
        ? const MembershipChangeEnded(MembershipChangeEnd.mayNotTakeOver)
        : const MembershipChangeRestricted();
  }

  /// The round after leaving normally takes the list away, and this dialog
  /// with it.
  Future<void> _finish() async {
    if (!_isCurrent) {
      return;
    }
    if (change is LeaveList) {
      final isListGone = await _isListGone();
      if (!_isCurrent) {
        return;
      }
      if (!isListGone) {
        state = const MembershipChangeEnded(MembershipChangeEnd.leftBeforeSync);
        return;
      }
    }
    state = const MembershipChangeDone();
  }
}

bool _isRejectedAs(ApiRequestResult result, String type) => switch (result) {
  ApiRequestFailed(failure: ApiRejection(type: final actualType)) =>
    actualType == type,
  _ => false,
};

bool _mayHaveSucceeded(ApiRequestResult result) => switch (result) {
  ApiAnswered() => true,
  ApiRequestFailed(:final failure) => !failure.isFinal,
};

MembershipChangeEnd? _endOf(ApiRequestResult result) => switch (result) {
  ApiRequestFailed(failure: ApiRejection(:final type)) => switch (type) {
    'member-not-found' => MembershipChangeEnd.memberAlreadyGone,
    'not-scope-owner' => MembershipChangeEnd.notOwner,
    'owner-cannot-leave' => MembershipChangeEnd.ownerCannotLeave,
    'ownership-offer-not-found' => MembershipChangeEnd.offerGone,
    'account-may-not-take-over-ownership' => MembershipChangeEnd.mayNotTakeOver,
    'owned-scope-limit-reached' => MembershipChangeEnd.tooManyOwnLists,
    'membership-limit-reached' => MembershipChangeEnd.tooManySharedLists,
    _ => null,
  },
  _ => null,
};

MembershipChangeAsking _askAgainAfter(ApiFailure failure) => switch (failure) {
  ApiUnanswered() => const MembershipChangeAsking(
    failure: MembershipChangeFailureReason.unanswered,
  ),
  ApiRejection(type: 'rate-limited', :final retryAfter) =>
    MembershipChangeAsking(
      failure: MembershipChangeFailureReason.rateLimited,
      retryAfter: retryAfter,
    ),
  ApiRejection() || ApiUnexpectedResponse() => const MembershipChangeAsking(
    failure: MembershipChangeFailureReason.failed,
  ),
};
