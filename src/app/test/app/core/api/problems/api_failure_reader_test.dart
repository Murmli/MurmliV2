import 'dart:convert';
import 'dart:io';

import 'package:app/app/core/api/problems/api_failure.dart';
import 'package:app/app/core/api/problems/api_failure_reader.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fakes/http_client_adapter.dart';

void main() {
  Future<ApiFailure> readFailureOf(
    Future<ResponseBody> Function(RequestOptions request) respond,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example'))
      ..httpClientAdapter = RecordingHttpClientAdapter(respond: respond);
    addTearDown(dio.close);
    try {
      await dio.put<Object?>('/v1/example');
    } on DioException catch (error) {
      return readApiFailure(error);
    }
    fail('The request succeeded');
  }

  Future<ApiFailure> readFailureOfResponse(
    int statusCode,
    String body, {
    String contentType = 'application/problem+json',
    String? retryAfter,
  }) => readFailureOf(
    (_) async => ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [contentType],
        'retry-after': [?retryAfter],
      },
    ),
  );

  Future<ApiFailure> readFailureOfProblem(
    int statusCode,
    Map<String, Object?> problem, {
    String? retryAfter,
  }) => readFailureOfResponse(
    statusCode,
    jsonEncode(problem),
    retryAfter: retryAfter,
  );

  group('readApiFailure', () {
    for (final (description, statusCode, problem, rejection) in [
      (
        'a reason',
        400,
        {
          'type': 'tag:murmli.de,2026:display-name-invalid',
          'reason': 'tooLong',
        },
        const ApiRejection('display-name-invalid', reason: 'tooLong'),
      ),
      (
        'the time of the next change',
        409,
        {
          'type': 'tag:murmli.de,2026:display-name-change-limit-reached',
          'nextChangeAt': 1798416000000,
        },
        const ApiRejection(
          'display-name-change-limit-reached',
          nextChangeAt: 1798416000000,
        ),
      ),
      (
        'only a type',
        410,
        {'type': 'tag:murmli.de,2026:account-gone'},
        const ApiRejection('account-gone'),
      ),
      (
        'fields of the wrong type',
        400,
        {
          'type': 'tag:murmli.de,2026:display-name-invalid',
          'reason': 1,
          'nextChangeAt': 'tomorrow',
        },
        const ApiRejection('display-name-invalid'),
      ),
    ]) {
      test('a problem with $description is a rejection', () async {
        expect(await readFailureOfProblem(statusCode, problem), rejection);
      });
    }

    for (final (retryAfter, wait) in [
      ('7', const Duration(seconds: 7)),
      ('0', null),
      ('Wed, 21 Oct 2026 07:28:00 GMT', null),
    ]) {
      test('a 429 with Retry-After "$retryAfter" waits $wait', () async {
        expect(
          await readFailureOfProblem(429, {
            'type': 'tag:murmli.de,2026:rate-limited',
          }, retryAfter: retryAfter),
          ApiRejection('rate-limited', retryAfter: wait),
        );
      });
    }

    test('a 503 with a problem type is an unexpected response', () async {
      expect(
        await readFailureOfProblem(503, {
          'type': 'tag:murmli.de,2026:service-unavailable',
        }),
        const ApiUnexpectedResponse(503),
      );
    });

    for (final (description, body, contentType) in [
      ('without a type', '{"status":400}', 'application/problem+json'),
      (
        'with a foreign type',
        '{"type":"https://tools.ietf.org/html/rfc9110#section-15.5.1"}',
        'application/problem+json',
      ),
      ('with a type that is no text', '{"type":1}', 'application/json'),
      ('with a list as body', '[]', 'application/json'),
      ('without a body', '', 'application/json'),
      ('with a page of a gateway', '<html></html>', 'text/html'),
    ]) {
      test('a 400 $description is an unexpected response', () async {
        expect(
          await readFailureOfResponse(400, body, contentType: contentType),
          const ApiUnexpectedResponse(400),
        );
      });
    }

    test('broken JSON is an unexpected response without a status', () async {
      expect(
        await readFailureOfResponse(400, '{"type":'),
        const ApiUnexpectedResponse(null),
      );
    });

    test('a failed connection is unanswered', () async {
      expect(
        await readFailureOf((_) => throw const SocketException('no network')),
        const ApiUnanswered(),
      );
    });
  });
}
