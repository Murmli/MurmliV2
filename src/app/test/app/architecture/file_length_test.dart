import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

const maxLines = 250;

const lineLimitExceptions = <String, String>{
  'lib/app/ui_kit/foundations/app_colors.dart': 'ThemeExtension with light and dark values plus copyWith and lerp over every field',
};

List<String> findLengthViolations(
  Map<String, String> sourcesByPath, {
  Map<String, String> exceptions = lineLimitExceptions,
}) {
  final violations = <String>[];
  for (final entry in sourcesByPath.entries) {
    final count = lineCount(entry.value);
    if (count > maxLines && !exceptions.containsKey(entry.key)) {
      violations.add('${entry.key}: $count lines');
    }
  }
  for (final path in exceptions.keys) {
    final source = sourcesByPath[path];
    if (source == null || lineCount(source) <= maxLines) {
      violations.add('$path: stale line limit exception');
    }
  }
  return violations;
}

String _linesOf(int count, {String lineBreak = '\n'}) =>
    'value$lineBreak' * count;

const _oversizedPath = 'lib/app/features/home/home_page.dart';
const _widgetbookPath = '../widgetbook/lib/use_cases/foundations/example.dart';
const _exceptionPath = 'lib/app/ui_kit/foundations/app_colors.dart';
const _exceptions = {_exceptionPath: 'a reason'};
const _noExceptions = <String, String>{};

void main() {
  group('file length', () {
    test('feature, ui kit and widgetbook files stay within the line limit', () {
      final sources = readSources([
        'lib/app/features',
        'lib/app/ui_kit',
        '../widgetbook/lib',
      ]);

      expect(sources.keys, anyElement(startsWith('lib/app/features/')));
      expect(sources.keys, anyElement(startsWith('lib/app/ui_kit/')));
      expect(sources.keys, anyElement(startsWith('../widgetbook/lib/')));
      expect(findLengthViolations(sources), isEmpty);
    });

    test('a file with 251 line breaks is reported', () {
      final violations = findLengthViolations({
        _oversizedPath: _linesOf(maxLines + 1),
      }, exceptions: _noExceptions);

      expect(violations, ['$_oversizedPath: 251 lines']);
    });

    test('a widgetbook file with 251 line breaks is reported', () {
      final violations = findLengthViolations({
        _widgetbookPath: _linesOf(maxLines + 1),
      }, exceptions: _noExceptions);

      expect(violations, ['$_widgetbookPath: 251 lines']);
    });

    test('an exception whose file is missing is reported as stale', () {
      final violations = findLengthViolations({
        _oversizedPath: _linesOf(1),
      }, exceptions: _exceptions);

      expect(violations, ['$_exceptionPath: stale line limit exception']);
    });

    test(
      'an exception whose file has 250 line breaks is reported as stale',
      () {
        final violations = findLengthViolations({
          _exceptionPath: _linesOf(maxLines),
        }, exceptions: _exceptions);

        expect(violations, ['$_exceptionPath: stale line limit exception']);
      },
    );

    test('a file with exactly 250 line breaks is not reported', () {
      final violations = findLengthViolations({
        _oversizedPath: _linesOf(maxLines),
      }, exceptions: _noExceptions);

      expect(violations, isEmpty);
    });

    test(
      'a file with 251 line breaks in the exception map is not reported',
      () {
        final violations = findLengthViolations({
          _exceptionPath: _linesOf(maxLines + 1),
        }, exceptions: _exceptions);

        expect(violations, isEmpty);
      },
    );

    test('a file whose 250 lines end with CRLF is not reported', () {
      final violations = findLengthViolations({
        _oversizedPath: _linesOf(maxLines, lineBreak: '\r\n'),
      }, exceptions: _noExceptions);

      expect(violations, isEmpty);
    });
  });
}
