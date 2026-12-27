import 'package:app/app/core/api/problems/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only a 4xx decides on a request', () {
    const expectations = <(ApiFailure, bool)>[
      (ApiRejection('scope-full'), true),
      (ApiUnexpectedResponse(400), true),
      (ApiUnexpectedResponse(499), true),
      (ApiUnexpectedResponse(500), false),
      (ApiUnexpectedResponse(302), false),
      (ApiUnexpectedResponse(null), false),
      (ApiUnanswered(), false),
    ];
    for (final (failure, isFinal) in expectations) {
      expect(failure.isFinal, isFinal, reason: '$failure');
    }
  });
}
