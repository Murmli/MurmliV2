import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/output.dart';

void main() {
  const jsonWebToken = 'eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiJhIn0.c2lnbmF0dXJl';
  const sessionToken = 'simulation-session-0a1b2c3d';

  String errorLine(String error) => jsonEncode({
    'type': 'error',
    'error': error,
    'stackTrace': 'convergence.dart 1:1',
    'isFailure': true,
  });

  group('maskTokens', () {
    test('a JSON web token inside a longer line is replaced', () {
      expect(
        maskTokens('Authorization: Bearer $jsonWebToken, retrying'),
        'Authorization: Bearer <token>, retrying',
      );
    });

    test('a session token inside a longer line is replaced', () {
      expect(
        maskTokens('session $sessionToken expired'),
        'session <token> expired',
      );
    });

    test('tokens inside a JSON string are replaced', () {
      expect(
        maskTokens('{"token":"$jsonWebToken","session":"$sessionToken"}'),
        '{"token":"<token>","session":"<token>"}',
      );
    });

    test('an ordinary line stays unchanged', () {
      const line = 'GET /v1/users/me 200 in 12 ms, trace id 0af7651916cd43dd';

      expect(maskTokens(line), line);
    });
  });

  group('TestEvent.parse', () {
    test('an error event becomes its error text with stack trace', () {
      final event = TestEvent.parse(errorLine('Devices a and b differ:'));

      expect(event.text, 'Devices a and b differ:\nconvergence.dart 1:1');
      expect(event.error, 'Devices a and b differ:');
    });

    test('a print event becomes its message', () {
      final event = TestEvent.parse(
        jsonEncode({'type': 'print', 'message': 'device a: round done'}),
      );

      expect(event.text, 'device a: round done');
      expect(event.error, isNull);
    });

    test('a plain line stays as it is', () {
      final event = TestEvent.parse('lib/main.dart:1:1: Error: not found');

      expect(event.text, 'lib/main.dart:1:1: Error: not found');
      expect(event.error, isNull);
    });
  });

  group('failureText', () {
    test('all error texts follow each other in order, masked', () {
      final events = [
        TestEvent.parse(errorLine('first $sessionToken')),
        TestEvent.parse('a plain line'),
        TestEvent.parse(errorLine('second')),
      ];

      expect(failureText(events: events), 'first <token>\nsecond');
    });

    test('without an error event the last 20 lines are returned, masked', () {
      final events = [
        for (var number = 1; number <= 24; number++)
          TestEvent.parse('line $number'),
        TestEvent.parse('token $jsonWebToken'),
      ];

      expect(failureText(events: events).split('\n'), [
        for (var number = 6; number <= 24; number++) 'line $number',
        'token <token>',
      ]);
    });
  });
}
