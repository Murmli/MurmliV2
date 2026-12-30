import 'dart:async';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/api/problems/api_failure.dart';
import 'package:app/app/core/api/problems/api_failure_reader.dart';
import 'package:app/app/core/api/requests/api_request_result.dart';
import 'package:app/app/core/api/requests/send_api_request.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../helpers/authentication.dart';
import '../../../../helpers/fakes/http_client_adapter.dart';
import '../../../../helpers/preferences.dart';
import '../../../../helpers/provider_container.dart';

void main() {
  const path = '/v1/example';
  const data = {'secret': 'hidden-secret'};

  Dio clientAnswering(Future<ResponseBody> Function() answer) => Dio(
    BaseOptions(baseUrl: 'https://api.example'),
  )..httpClientAdapter = RecordingHttpClientAdapter(respond: (_) => answer());

  test('a request without an answer ends as unanswered after 60 seconds, not '
      'before', () {
    fakeAsync((async) {
      final apiClient = clientAnswering(() => Completer<ResponseBody>().future);
      ApiRequestResult? result;
      unawaited(
        sendApiRequest(
          apiClient,
          path,
          method: 'POST',
          data: data,
        ).then((value) => result = value),
      );

      async.elapse(const Duration(seconds: 59));
      expect(result, isNull);
      async.elapse(const Duration(seconds: 1));

      expect(result, const ApiRequestFailed(ApiUnanswered()));
    });
  });

  test('neither an answer nor a failure leaves the time limit running', () {
    fakeAsync((async) {
      final answers = [
        jsonResponse({'done': true}),
        jsonResponse({}, statusCode: 500),
      ];
      final apiClient = clientAnswering(() async => answers.removeAt(0));
      final results = <ApiRequestResult>[];
      for (var request = 0; request < 2; request++) {
        unawaited(
          sendApiRequest(
            apiClient,
            path,
            method: 'POST',
            data: data,
          ).then(results.add),
        );
        async.elapse(const Duration(seconds: 1));
      }

      expect(results, const [
        ApiAnswered({'done': true}),
        ApiRequestFailed(ApiUnexpectedResponse(500)),
      ]);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('a request without a body sends none, and an answer without content '
      'is no failure', () async {
    final adapter = RecordingHttpClientAdapter();
    final apiClient = Dio(BaseOptions(baseUrl: 'https://api.example'))
      ..httpClientAdapter = adapter;

    final result = await sendApiRequest(apiClient, path, method: 'DELETE');

    expect(result, isA<ApiAnswered>());
    expect(adapter.requests.single.method, 'DELETE');
    expect(adapter.requests.single.data, isNull);
  });

  test('a request without a session counts as unanswered', () async {
    final container = createContainer(await createPreferences());
    final api = recordAuthenticationRequests(container).api;

    final result = await sendApiRequest(
      container.read(apiClientProvider),
      path,
      method: 'POST',
      data: data,
    );

    expect(result, const ApiRequestFailed(ApiUnanswered()));
    expect(api.requests, isEmpty);
  });

  test('a rejected request opens no error dialog, and no log line contains '
      'its query, body or headers', () async {
    final container = createContainer(await createPreferences());
    await signIn(container);
    recordAuthenticationRequests(
      container,
      respondFromApi: (_) async => jsonResponse({
        'type': '${apiProblemTypePrefix}scope-full',
      }, statusCode: 409),
    );

    final result = await sendApiRequest(
      container.read(apiClientProvider),
      path,
      method: 'POST',
      queryParameters: {'cursor': 'hidden-cursor'},
      data: data,
      headers: {operationIdHeader: 'hidden-operation'},
    );

    expect(result, const ApiRequestFailed(ApiRejection('scope-full')));
    expect(container.read(failedApiRequestTraceIdProvider), isNull);
    final log = container
        .read(talkerProvider)
        .history
        .map((entry) => entry.generateTextMessage())
        .join('\n');
    expect(log, contains(path));
    expect(log, isNot(contains('hidden')));
  });

  test('the text of an answer and of a state around it hides the body', () {
    const answer = ApiAnswered({'link': 'hidden-link'});

    final text = '$answer ${const AsyncData<ApiRequestResult>(answer)}';

    expect(text, contains('ApiAnswered'));
    expect(text, isNot(contains('hidden')));
  });
}
