import 'package:flutter_test/flutter_test.dart';

Matcher reports(List<String> texts) => throwsA(
  isA<TestFailure>().having(
    (failure) => failure.message,
    'message',
    allOf([for (final text in texts) contains(text)]),
  ),
);
