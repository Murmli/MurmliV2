import 'package:flutter_test/flutter_test.dart';

import '../tool/check_lockfiles.dart';

void main() {
  group('findMismatches', () {
    test('same versions for shared packages report nothing', () {
      expect(
        findMismatches({'a': '1.0.0', 'b': '2.0.0'}, {'a': '1.0.0'}),
        isEmpty,
      );
    });

    test('differing version of a shared package reports one line', () {
      expect(findMismatches({'a': '1.0.0'}, {'a': '1.1.0'}), [
        'a: 1.0.0 in app, 1.1.0 in widgetbook',
      ]);
    });

    test('packages only in the widgetbook report nothing', () {
      expect(
        findMismatches({}, {'app': '1.0.0+1', 'widgetbook': '3.25.0'}),
        isEmpty,
      );
    });
  });

  group('findFlutterVersionMismatch', () {
    test('same Flutter version in both files reports nothing', () {
      expect(
        findFlutterVersionMismatch(
          '{"flutter": "3.50.0"}',
          '{"flutter": "3.50.0"}',
        ),
        isNull,
      );
    });

    test('differing Flutter versions report a line naming both', () {
      expect(
        findFlutterVersionMismatch(
          '{"flutter": "3.50.0"}',
          '{"flutter": "3.51.0"}',
        ),
        'Flutter version: 3.50.0 in app, 3.51.0 in widgetbook',
      );
    });
  });
}
