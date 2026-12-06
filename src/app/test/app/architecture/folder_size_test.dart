import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

const maxDartFilesPerFolder = 10;

const folderSizeExceptions = <String, String>{};

const _driftSchemaFolder = 'test/drift/app_database/generated';

List<String> findFolderSizeViolations(
  Iterable<String> paths, {
  Map<String, String> exceptions = folderSizeExceptions,
}) {
  final countsByFolder = <String, int>{};
  for (final path in paths) {
    final folder = path.substring(0, path.lastIndexOf('/'));
    if (folder != _driftSchemaFolder) {
      countsByFolder[folder] = (countsByFolder[folder] ?? 0) + 1;
    }
  }
  final violations = <String>[];
  for (final folder in countsByFolder.keys.toList()..sort()) {
    final count = countsByFolder[folder]!;
    if (count > maxDartFilesPerFolder && !exceptions.containsKey(folder)) {
      violations.add('$folder: $count Dart files');
    }
  }
  for (final folder in exceptions.keys) {
    if ((countsByFolder[folder] ?? 0) <= maxDartFilesPerFolder) {
      violations.add('$folder: stale folder size exception');
    }
  }
  return violations;
}

List<String> _filesIn(String folder, int count) => [
  for (var index = 0; index < count; index++) '$folder/file_$index.dart',
];

const _exampleFolder = 'lib/app/features/example';
const _widgetbookFolder = '../widgetbook/lib/use_cases/components';
const _exceptions = {_exampleFolder: 'a reason'};
const _noExceptions = <String, String>{};

void main() {
  group('folder size', () {
    test('lib, test and widgetbook folders stay within the file limit', () {
      final paths = readSources(['lib', 'test', widgetbookLibrary]).keys;

      expect(paths, anyElement(startsWith('lib/')));
      expect(paths, anyElement(startsWith('test/')));
      expect(paths, anyElement(startsWith('../widgetbook/lib/')));
      expect(findFolderSizeViolations(paths), isEmpty);
    });

    test('a folder with 11 Dart files is reported', () {
      final violations = findFolderSizeViolations(
        _filesIn(_exampleFolder, maxDartFilesPerFolder + 1),
        exceptions: _noExceptions,
      );

      expect(violations, ['$_exampleFolder: 11 Dart files']);
    });

    test('a widgetbook folder with 11 Dart files is reported', () {
      final violations = findFolderSizeViolations(
        _filesIn(_widgetbookFolder, maxDartFilesPerFolder + 1),
        exceptions: _noExceptions,
      );

      expect(violations, ['$_widgetbookFolder: 11 Dart files']);
    });

    test('a folder with exactly 10 Dart files is not reported', () {
      final violations = findFolderSizeViolations(
        _filesIn(_exampleFolder, maxDartFilesPerFolder),
        exceptions: _noExceptions,
      );

      expect(violations, isEmpty);
    });

    test('files in a subfolder do not count for the parent folder', () {
      final violations = findFolderSizeViolations([
        ..._filesIn(_exampleFolder, maxDartFilesPerFolder),
        ..._filesIn('$_exampleFolder/sub', 5),
      ], exceptions: _noExceptions);

      expect(violations, isEmpty);
    });

    test('the generated drift schema folder is not reported', () {
      final violations = findFolderSizeViolations(
        _filesIn(_driftSchemaFolder, maxDartFilesPerFolder + 1),
        exceptions: _noExceptions,
      );

      expect(violations, isEmpty);
    });

    test('an exception whose folder has no files is reported as stale', () {
      final violations = findFolderSizeViolations(
        _filesIn('lib/app/features/other', 1),
        exceptions: _exceptions,
      );

      expect(violations, ['$_exampleFolder: stale folder size exception']);
    });

    test(
      'an exception whose folder has 10 Dart files is reported as stale',
      () {
        final violations = findFolderSizeViolations(
          _filesIn(_exampleFolder, maxDartFilesPerFolder),
          exceptions: _exceptions,
        );

        expect(violations, ['$_exampleFolder: stale folder size exception']);
      },
    );

    test(
      'a folder with 11 Dart files in the exception map is not reported',
      () {
        final violations = findFolderSizeViolations(
          _filesIn(_exampleFolder, maxDartFilesPerFolder + 1),
          exceptions: _exceptions,
        );

        expect(violations, isEmpty);
      },
    );
  });
}
