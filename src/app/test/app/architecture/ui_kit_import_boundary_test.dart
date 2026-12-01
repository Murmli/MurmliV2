import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

class _CheckedRoot {
  const _CheckedRoot(this.directory, this.allowedPrefixes);

  final String directory;
  final List<String> allowedPrefixes;
}

class _ForbiddenReach {
  const _ForbiddenReach(this.fromDirectory, this.toDirectory);

  final String fromDirectory;
  final String toDirectory;
}

const checkedRoots = [
  _CheckedRoot('lib/app/ui_kit/', ['lib/app/ui_kit/']),
];

const forbiddenReaches = [
  _ForbiddenReach('lib/app/ui_kit/foundations/', 'lib/app/ui_kit/components/'),
];

const allowedPackages = {
  'flutter',
  'material_ui',
  'flutter_svg',
  'flutter_hooks',
};

const allowedDartLibraries = {
  'async',
  'collection',
  'convert',
  'math',
  'typed_data',
  'ui',
};

List<String> findKitImportViolations(Map<String, String> sourcesByPath) {
  final violations = <String>[];
  for (final entry in sourcesByPath.entries) {
    final path = entry.key.replaceAll(r'\', '/');
    final root = checkedRoots
        .where((candidate) => path.startsWith(candidate.directory))
        .firstOrNull;
    if (root == null) {
      continue;
    }
    for (final target in directiveTargets(entry.value)) {
      final reason = _violationReason(path, target, root);
      if (reason != null) {
        violations.add('$path imports $target: $reason');
      }
    }
  }
  return violations;
}

String? _violationReason(String path, String target, _CheckedRoot root) {
  if (target.startsWith('dart:')) {
    return allowedDartLibraries.contains(target.substring('dart:'.length))
        ? null
        : 'dart library is not allowed';
  }
  if (target.startsWith('package:') && !target.startsWith('package:app/')) {
    final packageName = target.substring('package:'.length).split('/').first;
    return allowedPackages.contains(packageName)
        ? null
        : 'package is not allowed';
  }
  final resolved = resolveImport(path, target);
  if (!root.allowedPrefixes.any(resolved.startsWith)) {
    return 'reaches $resolved outside the allowed paths';
  }
  final forbiddenReach = forbiddenReaches.any(
    (reach) =>
        path.startsWith(reach.fromDirectory) &&
        resolved.startsWith(reach.toDirectory),
  );
  return forbiddenReach ? 'reaches $resolved from a lower layer' : null;
}

class _Example {
  const _Example(this.description, this.source, {this.path = _foundationsFile});

  factory _Example.importing(String target, {String path = _foundationsFile}) =>
      _Example(target, "import '$target';", path: path);

  final String description;
  final String source;
  final String path;
}

const _foundationsFile = 'lib/app/ui_kit/foundations/example.dart';
const _componentsFile = 'lib/app/ui_kit/components/example.dart';

final _forbiddenExamples = [
  _Example.importing('../../core/router/app_router.dart'),
  _Example.importing('package:app/app/features/home/home_page.dart'),
  _Example.importing('../../../i18n/strings.g.dart'),
  _Example.importing('package:hooks_riverpod/hooks_riverpod.dart'),
  _Example.importing('package:riverpod_annotation/riverpod_annotation.dart'),
  _Example.importing('package:drift/drift.dart'),
  _Example.importing('package:dio/dio.dart'),
  _Example.importing('package:auto_route/auto_route.dart'),
  _Example.importing('package:slang_flutter/slang_flutter.dart'),
  _Example.importing('package:talker/talker.dart'),
  _Example.importing('package:shared_preferences/shared_preferences.dart'),
  _Example.importing('package:sentry_flutter/sentry_flutter.dart'),
  _Example.importing(
    'package:flutter_secure_storage/flutter_secure_storage.dart',
  ),
  _Example.importing('dart:io'),
  _Example.importing('dart:ffi'),
  _Example.importing('../components/button.dart'),
  _Example.importing('package:app/app/ui_kit/../core/x.dart'),
  _Example.importing('file:///x.dart'),
  _Example.importing('/abs/x.dart'),
  _Example.importing('package:murmli_widgetbook/main.dart'),
  const _Example(
    'a second directive on the same line',
    "import 'app_colors.dart'; import 'package:dio/dio.dart';",
  ),
  const _Example(
    'an export of a feature',
    "export '../../features/home/home_page.dart';",
  ),
  const _Example('a conditional import with a forbidden second branch', '''
import 'app_colors.dart'
    if (dart.library.io) 'package:dio/dio.dart';
'''),
];

final _allowedExamples = [
  _Example.importing('package:material_ui/material_ui.dart'),
  _Example.importing('package:flutter/services.dart'),
  _Example.importing('package:flutter_svg/flutter_svg.dart'),
  _Example.importing('package:flutter_hooks/flutter_hooks.dart'),
  _Example.importing('dart:math'),
  _Example.importing('dart:ui'),
  _Example.importing('app_colors.dart'),
  _Example.importing('package:app/app/ui_kit/foundations/app_spacing.dart'),
  _Example.importing('../foundations/app_colors.dart', path: _componentsFile),
  _Example.importing(
    'package:app/app/ui_kit/components/../foundations/app_spacing.dart',
  ),
];

final _hiddenExamples = [
  const _Example('a line comment', "// import 'package:dio/dio.dart';"),
  const _Example(
    'a nested block comment',
    "/* outer /* import 'package:dio/dio.dart'; */ still a comment */",
  ),
  const _Example('a doc comment', "/// import 'package:dio/dio.dart';"),
  const _Example('a triple quoted string', r"""
const text = '''
import 'package:dio/dio.dart';
''';
"""),
];

void main() {
  group('ui kit import boundary', () {
    test('the ui kit imports only allowed libraries and its own files', () {
      final sources = readSources(['lib/app/ui_kit']);

      expect(sources, isNotEmpty);
      expect(findKitImportViolations(sources), isEmpty);
    });

    for (final example in _forbiddenExamples) {
      test('a ui kit file importing ${example.description} is reported', () {
        final violations = findKitImportViolations({
          example.path: example.source,
        });

        expect(violations, hasLength(1));
      });
    }

    for (final example in _allowedExamples) {
      test(
        'a ui kit file importing ${example.description} is not reported',
        () {
          final violations = findKitImportViolations({
            example.path: example.source,
          });

          expect(violations, isEmpty);
        },
      );
    }

    for (final example in _hiddenExamples) {
      test('an import inside ${example.description} is not reported', () {
        final violations = findKitImportViolations({
          example.path: example.source,
        });

        expect(violations, isEmpty);
      });
    }

    test('a file outside the ui kit is not checked', () {
      final violations = findKitImportViolations({
        'lib/app/features/home/home_page.dart':
            "import 'package:dio/dio.dart';",
      });

      expect(violations, isEmpty);
    });

    test('windows path separators resolve like forward slashes', () {
      final violations = findKitImportViolations({
        r'lib\app\ui_kit\foundations\example.dart':
            "import '../../core/x.dart';",
      });

      expect(violations, hasLength(1));
      expect(violations.single, contains(_foundationsFile));
    });

    test('the widgetbook package name matches the name the gates resolve', () {
      final pubspec = File('../widgetbook/pubspec.yaml').readAsStringSync();
      final name = RegExp(
        r'^name:\s*(\S+)',
        multiLine: true,
      ).firstMatch(pubspec)!.group(1);

      expect(name, widgetbookPackage);
    });
  });
}
