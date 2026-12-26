import 'package:dio/dio.dart';

import 'api_failure.dart';

const apiProblemTypePrefix = 'tag:murmli.de,2026:';

ApiFailure readApiFailure(DioException error) {
  final response = error.response;
  if (response == null) {
    return error.error is FormatException
        ? const ApiUnexpectedResponse(null)
        : const ApiUnanswered();
  }
  final statusCode = response.statusCode;
  final body = response.data;
  if (statusCode != null && statusCode < 500 && body is Map<String, Object?>) {
    if (body['type'] case final String type
        when type.startsWith(apiProblemTypePrefix)) {
      return ApiRejection(
        type.substring(apiProblemTypePrefix.length),
        reason: switch (body['reason']) {
          final String reason => reason,
          _ => null,
        },
        nextChangeAt: switch (body['nextChangeAt']) {
          final int nextChangeAt => nextChangeAt,
          _ => null,
        },
        retryAfter: readRetryAfter(response.headers),
      );
    }
  }
  return ApiUnexpectedResponse(statusCode);
}

/// Returns `null` for anything but whole seconds from 1, also for the date
/// that HTTP allows as well.
Duration? readRetryAfter(Headers headers) {
  if (headers['retry-after'] case [final value]) {
    final seconds = int.tryParse(value.trim());
    if (seconds != null && seconds >= 1) {
      return Duration(seconds: seconds);
    }
  }
  return null;
}
