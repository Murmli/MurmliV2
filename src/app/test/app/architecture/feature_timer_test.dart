import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

const featuresRoot = 'lib/app/features/';

final _timerCall = RegExp(
  r'\b(?:Timer\s*\(|Timer\s*\.\s*(?:new|periodic)\s*\(|'
  r'Future\s*(?:<(?:[^<>;]|<[^<>;]*>)*>)?\s*\.\s*delayed\s*\()',
);

final _whitespace = RegExp(r'\s+');

List<String> findTimerViolations(Map<String, String> sourcesByPath) {
  final violations = <String>[];
  for (final entry in sourcesByPath.entries) {
    final path = entry.key.replaceAll(r'\', '/');
    if (!path.startsWith(featuresRoot)) {
      continue;
    }
    final code = stripCommentsAndStrings(entry.value);
    for (final match in _timerCall.allMatches(code)) {
      final line = '\n'.allMatches(code.substring(0, match.start)).length + 1;
      final call = match.group(0)!.replaceAll(_whitespace, '');
      violations.add('$path:$line: $call');
    }
  }
  return violations;
}

class _ReportedExample {
  const _ReportedExample(
    this.description,
    this.source,
    this.line,
    this.matchedText,
  );

  final String description;
  final String source;
  final int line;
  final String matchedText;
}

class _Form {
  const _Form(this.description, this.code);

  final String description;
  final String code;
}

class _Hiding {
  const _Hiding(this.description, this.wrap);

  final String description;
  final String Function(String code) wrap;
}

class _AllowedExample {
  const _AllowedExample(this.description, this.path, this.source);

  final String description;
  final String path;
  final String source;
}

const _examplePath = 'lib/app/features/home/home_page.dart';

const _reportedExamples = [
  _ReportedExample(
    'a Timer constructor call',
    'final duration = Duration.zero;\n'
        'final timer = Timer(duration, () {});',
    2,
    'Timer(',
  ),
  _ReportedExample(
    'a periodic Timer',
    'final timer = Timer.periodic(duration, (_) {});',
    1,
    'Timer.periodic(',
  ),
  _ReportedExample(
    'a delayed Future',
    'void load() {}\n\nFuture<void> wait() => Future.delayed(duration);',
    3,
    'Future.delayed(',
  ),
  _ReportedExample(
    'a Timer call with whitespace before the parenthesis',
    'final timer = Timer  (duration, () {});',
    1,
    'Timer(',
  ),
  _ReportedExample(
    'a periodic Timer split over two lines',
    'final duration = Duration.zero;\n'
        'final timer = Timer\n'
        '    .periodic(duration, (_) {});',
    2,
    'Timer.periodic(',
  ),
  _ReportedExample(
    'a generic delayed Future',
    'Future<void> wait() => Future<void>.delayed(duration);',
    1,
    'Future<void>.delayed(',
  ),
  _ReportedExample(
    'a delayed Future with a nested type argument',
    'final result = Future<List<int>>.delayed(duration);',
    1,
    'Future<List<int>>.delayed(',
  ),
  _ReportedExample(
    'a Timer.new constructor call',
    'final timer = Timer.new(duration, () {});',
    1,
    'Timer.new(',
  ),
];

const _hiddenForms = [
  _Form('a Timer constructor call', 'Timer(duration, callback)'),
  _Form('a periodic Timer', 'Timer.periodic(duration, callback)'),
  _Form('a delayed Future', 'Future.delayed(duration)'),
  _Form('a generic delayed Future', 'Future<void>.delayed(duration)'),
  _Form('a Timer.new constructor call', 'Timer.new(duration, callback)'),
];

final _hidings = [
  _Hiding('a line comment', (code) => '// $code'),
  _Hiding('a block comment', (code) => '/* $code */'),
  _Hiding('a string literal', (code) => "final text = '$code';"),
];

const _allowedExamples = [
  _AllowedExample(
    'a Future type without delayed',
    _examplePath,
    'Future<void> wait() => load();',
  ),
  _AllowedExample(
    'a longer identifier ending in Timer',
    _examplePath,
    'final value = FakeTimer(duration);',
  ),
  _AllowedExample(
    'a private identifier ending in Timer',
    _examplePath,
    'final value = _Timer(duration);',
  ),
  _AllowedExample(
    'a Timer type annotation without a call',
    _examplePath,
    'Timer? pending;',
  ),
  _AllowedExample('Timer.run', _examplePath, 'Timer.run(callback);'),
  _AllowedExample(
    'scheduleMicrotask',
    _examplePath,
    'scheduleMicrotask(callback);',
  ),
  _AllowedExample(
    'a Timer constructor call in a file under core',
    'lib/app/core/sync/sync_scheduler.dart',
    'final timer = Timer(duration, () {});',
  ),
];

void main() {
  group('feature timer', () {
    test('features start no timers of their own', () {
      final sources = readSources(['lib/app/features']);

      expect(sources, isNotEmpty);
      expect(sources.keys, anyElement(startsWith(featuresRoot)));
      expect(findTimerViolations(sources), isEmpty);
    });

    for (final example in _reportedExamples) {
      test('${example.description} is reported with path and line', () {
        final violations = findTimerViolations({_examplePath: example.source});

        expect(violations, [
          '$_examplePath:${example.line}: ${example.matchedText}',
        ]);
      });
    }

    for (final form in _hiddenForms) {
      for (final hiding in _hidings) {
        test(
          '${form.description} inside ${hiding.description} is not reported',
          () {
            final violations = findTimerViolations({
              _examplePath: hiding.wrap(form.code),
            });

            expect(violations, isEmpty);
          },
        );
      }
    }

    for (final example in _allowedExamples) {
      test('${example.description} is not reported', () {
        final violations = findTimerViolations({example.path: example.source});

        expect(violations, isEmpty);
      });
    }
  });
}
