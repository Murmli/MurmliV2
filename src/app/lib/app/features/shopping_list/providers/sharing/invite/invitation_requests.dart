import 'package:clock/clock.dart';
import 'package:dio/dio.dart';

import '../../../../../core/api/problems/api_failure.dart';
import '../../../../../core/api/requests/api_request_result.dart';
import '../../../../../core/api/requests/send_api_request.dart';
import '../../../models/sharing/invite/invite_failure.dart';
import '../../../models/sharing/invite/open_invitation.dart';
import '../../../models/sharing/invite/remembered_invitation.dart';

/// Not a dart_mappable class: its mapper would print the link of a new
/// invitation.
sealed class InvitationResult<T> {
  const InvitationResult();
}

final class InvitationAnswered<T> extends InvitationResult<T> {
  const InvitationAnswered(this.value);

  final T value;
}

final class InvitationRequestFailed<T> extends InvitationResult<T> {
  const InvitationRequestFailed(this.failure);

  final InviteFailure failure;
}

/// The requests about the invitations to one list, for as long as [isCurrent].
class InvitationRequests {
  const InvitationRequests({
    required this.listId,
    required this.apiClient,
    required this.clock,
    required this.isCurrent,
    required this.mayCreate,
    required this.runRound,
  });

  final String listId;
  final Dio apiClient;
  final Clock clock;
  final bool Function() isCurrent;
  final bool Function() mayCreate;
  final Future<void> Function() runRound;

  String get _path => '/v1/scopes/$listId/invitations';

  Future<InvitationResult<RememberedInvitation>> create() => _send(
    InviteStep.create,
    'POST',
    _path,
    (body) => switch (body) {
      {'invitationId': final String invitationId, 'link': final String link} =>
        RememberedInvitation(invitationId: invitationId, link: link),
      _ => null,
    },
  );

  Future<InvitationResult<List<OpenInvitation>>> load() => _send(
    InviteStep.load,
    'GET',
    _path,
    (body) => readOpenInvitations(body, receivedAt: clock.now()),
  );

  Future<InvitationResult<()>> revoke(String invitationId) =>
      _send(InviteStep.revoke, 'DELETE', '$_path/$invitationId', (_) => ());

  Future<InvitationResult<T>> _send<T extends Object>(
    InviteStep step,
    String method,
    String path,
    T? Function(Object? body) read,
  ) async {
    var result = await sendApiRequest(apiClient, path, method: method);
    if (result
        case ApiRequestFailed(failure: ApiRejection(type: 'scope-not-found'))
        when isCurrent()) {
      await runRound();
      if (isCurrent() && (step != InviteStep.create || mayCreate())) {
        result = await sendApiRequest(apiClient, path, method: method);
      }
    }
    return switch (result) {
      ApiAnswered(:final body) => switch (read(body)) {
        final value? => InvitationAnswered(value),
        null => InvitationRequestFailed(
          InviteFailure(step, InviteFailureReason.failed),
        ),
      },
      ApiRequestFailed(:final failure) => InvitationRequestFailed(
        _readFailure(step, failure),
      ),
    };
  }
}

InviteFailure _readFailure(InviteStep step, ApiFailure failure) =>
    InviteFailure(step, switch (failure) {
      ApiUnanswered() => InviteFailureReason.unanswered,
      ApiUnexpectedResponse() => InviteFailureReason.failed,
      ApiRejection(:final type) => switch (type) {
        'not-scope-owner' => InviteFailureReason.notOwner,
        'account-may-not-share' => InviteFailureReason.mayNotShare,
        'invitation-limit-reached' => InviteFailureReason.limitReached,
        'rate-limited' => InviteFailureReason.rateLimited,
        _ => InviteFailureReason.failed,
      },
    }, retryAfter: failure is ApiRejection ? failure.retryAfter : null);
