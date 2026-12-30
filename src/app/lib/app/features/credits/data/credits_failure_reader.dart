import '../../../core/api/problems/api_failure.dart';
import '../../../core/api/requests/api_request_result.dart';
import '../models/credits_failure_reason.dart';

/// Why [result] brought nothing to show. An answer only gets here when it is
/// unreadable.
CreditsFailureReason readCreditsFailure(ApiRequestResult result) =>
    switch (result) {
      ApiRequestFailed(failure: ApiUnanswered()) =>
        CreditsFailureReason.unanswered,
      ApiRequestFailed() || ApiAnswered() => CreditsFailureReason.failed,
    };
