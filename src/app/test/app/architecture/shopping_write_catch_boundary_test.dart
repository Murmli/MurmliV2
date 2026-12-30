import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

const shoppingListRoot = 'lib/app/features/shopping_list';

final _catchClause = RegExp(
  r'\bcatch\s*\(|\}\s*on\s+[A-Z]\w*(?:<[^<>;{}]*>)?\s*(?:catch\b|\{)',
);

const catchExceptions = <String, String>{
  'lib/app/features/shopping_list/providers/shopping_write_guard.dart': 'The guard is the one place that turns expected write errors into a ShoppingWriteResult',
  'lib/app/features/shopping_list/data/shopping_list_exceptions.dart': 'Translates a sync limit into ShoppingListLimitExceededException and rethrows it',
  'lib/app/features/shopping_list/providers/items/shopping_item_entry_provider.dart': 'A parser failure falls back to a miscellaneous item instead of reaching the user',
  'lib/app/features/shopping_list/providers/sharing/invite/invite_operations.dart': 'An unexpected error ends only its step of inviting, shows as a failure and is reported',
};

List<String> findCatchViolations(
  Map<String, String> sourcesByPath, {
  Map<String, String> exceptions = catchExceptions,
}) {
  final violations = <String>[];
  final pathsWithCatch = <String>{};
  for (final entry in sourcesByPath.entries) {
    final path = entry.key.replaceAll(r'\', '/');
    if (!path.startsWith('$shoppingListRoot/')) {
      continue;
    }
    final code = stripCommentsAndStrings(entry.value);
    for (final match in _catchClause.allMatches(code)) {
      pathsWithCatch.add(path);
      if (exceptions.containsKey(path)) {
        continue;
      }
      final line = '\n'.allMatches(code.substring(0, match.start)).length + 1;
      final clause = match.group(0)!.trim();
      violations.add('$path:$line: $clause');
    }
  }
  for (final path in exceptions.keys) {
    if (!pathsWithCatch.contains(path)) {
      violations.add('$path: stale catch exception');
    }
  }
  return violations;
}

const _examplePath = 'lib/app/features/shopping_list/views/example_view.dart';
const _exceptionPath =
    'lib/app/features/shopping_list/providers/example_guard.dart';
const _exceptions = {_exceptionPath: 'a reason'};
const _noExceptions = <String, String>{};

const _reportedExamples = [
  (
    'a plain catch clause',
    'void run() {\n  try {\n    write();\n  } catch (error) {}\n}',
    4,
    'catch (',
  ),
  (
    'a typed on-catch clause',
    'void run() {\n  try {\n    write();\n  } on StateError catch (error) {}\n}',
    4,
    '} on StateError catch',
  ),
  (
    'an on clause without a binding',
    'void run() {\n  try {\n    write();\n  } on StateError {\n  }\n}',
    4,
    '} on StateError {',
  ),
];

const _allowedExamples = [
  'final value = catchError;',
  'future.catchError(handle);',
  'extension ShoppingLabel on String {}',
  'final label = (String text) => text;',
];

void main() {
  group('shopping write catch boundary', () {
    test('catch clauses appear only at the allowed sites', () {
      final sources = readSources([shoppingListRoot]);

      expect(sources, isNotEmpty);
      expect(sources.keys, anyElement(startsWith(shoppingListRoot)));
      expect(findCatchViolations(sources), isEmpty);
    });

    for (final example in _reportedExamples) {
      test('${example.$1} outside the allow list is reported with path and '
          'line', () {
        final violations = findCatchViolations({
          _examplePath: example.$2,
        }, exceptions: _noExceptions);

        expect(violations, ['$_examplePath:${example.$3}: ${example.$4}']);
      });
    }

    test('a catch clause in an allowed file is not reported', () {
      final violations = findCatchViolations({
        _exceptionPath:
            'void run() {\n  try {\n    write();\n  } catch (e) {}\n}',
      }, exceptions: _exceptions);

      expect(violations, isEmpty);
    });

    test('a catch clause in a comment or string is not reported', () {
      final violations = findCatchViolations({
        _examplePath: "// } catch (error) {}\nfinal text = 'catch (error)';",
      }, exceptions: _noExceptions);

      expect(violations, isEmpty);
    });

    test(
      'a catch clause outside the shopping list feature is not reported',
      () {
        final violations = findCatchViolations({
          'lib/app/features/home/home_page.dart':
              'void run() {\n  try {\n    write();\n  } catch (error) {}\n}',
        }, exceptions: _noExceptions);

        expect(violations, isEmpty);
      },
    );

    test('an allow list entry whose file has no catch clause is reported as '
        'stale', () {
      final violations = findCatchViolations({
        _exceptionPath: 'final value = 1;',
      }, exceptions: _exceptions);

      expect(violations, ['$_exceptionPath: stale catch exception']);
    });

    test('an allow list entry whose file is missing is reported as stale', () {
      final violations = findCatchViolations({
        _examplePath: 'final value = 1;',
      }, exceptions: _exceptions);

      expect(violations, ['$_exceptionPath: stale catch exception']);
    });

    for (final example in _allowedExamples) {
      test('$example is not reported', () {
        final violations = findCatchViolations({
          _examplePath: example,
        }, exceptions: _noExceptions);

        expect(violations, isEmpty);
      });
    }
  });
}
