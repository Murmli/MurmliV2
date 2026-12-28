import 'package:dart_mappable/dart_mappable.dart';

import '../problems/api_failure.dart';

part 'api_request_result.mapper.dart';

@MappableClass()
sealed class ApiRequestResult with ApiRequestResultMappable {
  const ApiRequestResult();
}

@MappableClass()
final class ApiAnswered extends ApiRequestResult with ApiAnsweredMappable {
  const ApiAnswered(this.body);

  final Object? body;

  /// Leaves out [body], which may contain a secret such as an invitation link.
  @override
  String toString() => 'ApiAnswered';
}

@MappableClass()
final class ApiRequestFailed extends ApiRequestResult
    with ApiRequestFailedMappable {
  const ApiRequestFailed(this.failure);

  final ApiFailure failure;
}
