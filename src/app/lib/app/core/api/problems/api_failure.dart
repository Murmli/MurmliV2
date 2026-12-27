import 'package:dart_mappable/dart_mappable.dart';

part 'api_failure.mapper.dart';

@MappableClass()
sealed class ApiFailure with ApiFailureMappable {
  const ApiFailure();

  /// Whether the server has decided on the request with a 4xx, so the next
  /// attempt needs a new operation id.
  bool get isFinal => switch (this) {
    ApiRejection() => true,
    ApiUnexpectedResponse(:final statusCode?) =>
      statusCode >= 400 && statusCode < 500,
    ApiUnexpectedResponse() || ApiUnanswered() => false,
  };
}

@MappableClass()
final class ApiRejection extends ApiFailure with ApiRejectionMappable {
  const ApiRejection(
    this.type, {
    this.reason,
    this.nextChangeAt,
    this.retryAfter,
  });

  /// Without the prefix all problem types of the API share, such as
  /// `account-gone`.
  final String type;
  final String? reason;

  /// Unix time in milliseconds.
  final int? nextChangeAt;
  final Duration? retryAfter;
}

/// No response arrived, so the server may still have carried out the request.
@MappableClass()
final class ApiUnanswered extends ApiFailure with ApiUnansweredMappable {
  const ApiUnanswered();
}

/// A server error, or a response that is no problem of the API, such as the
/// error page of a gateway.
@MappableClass()
final class ApiUnexpectedResponse extends ApiFailure
    with ApiUnexpectedResponseMappable {
  const ApiUnexpectedResponse(this.statusCode);

  /// `null` when the body could not be decoded, because dio then drops the
  /// response.
  final int? statusCode;
}
