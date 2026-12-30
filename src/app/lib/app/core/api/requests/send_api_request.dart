import 'dart:async';

import 'package:dio/dio.dart';

import '../api_client_provider.dart';
import '../problems/api_failure_reader.dart';
import 'api_request_result.dart';
import 'api_request_timeout.dart';

const operationIdHeader = 'Murmli-Operation-Id';

/// For requests whose caller shows every failure itself: the error dialog
/// stays away. A request cancelled by the time limit or for lack of a session
/// counts as unanswered.
Future<ApiRequestResult> sendApiRequest(
  Dio apiClient,
  String path, {
  required String method,
  Map<String, Object?>? queryParameters,
  Object? data,
  Map<String, String>? headers,
}) async {
  final cancelToken = CancelToken();
  final timeout = Timer(apiRequestTimeout, cancelToken.cancel);
  try {
    final response = await apiClient.request<Object?>(
      path,
      queryParameters: queryParameters,
      data: data,
      cancelToken: cancelToken,
      options: Options(
        method: method,
        headers: headers,
        extra: {unreportedFailureKey: true},
      ),
    );
    return ApiAnswered(response.data);
  } on DioException catch (error) {
    return ApiRequestFailed(readApiFailure(error));
  } finally {
    timeout.cancel();
  }
}
