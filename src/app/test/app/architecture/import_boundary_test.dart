import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

class _ImportRule {
  const _ImportRule({
    required this.name,
    required this.filePattern,
    required this.allowedPackages,
    required this.allowedTargets,
    this.forbiddenTargets = const [],
  });

  final String name;
  final String filePattern;
  final Set<String> allowedPackages;
  final List<String> allowedTargets;
  final List<String> forbiddenTargets;
}

class _ForbiddenReach {
  const _ForbiddenReach(this.fromDirectory, this.toDirectory);

  final String fromDirectory;
  final String toDirectory;
}

const _kitPackages = {
  'flutter',
  'material_ui',
  'flutter_svg',
  'flutter_hooks',
};

const importRules = [
  _ImportRule(
    name: 'symbols',
    filePattern: r'^lib/app/ui_kit/foundations/app_symbols\.dart$',
    allowedPackages: {..._kitPackages, 'material_symbols_icons'},
    allowedTargets: [r'^lib/app/ui_kit/'],
  ),
  _ImportRule(
    name: 'ui kit',
    filePattern: r'^lib/app/ui_kit/',
    allowedPackages: _kitPackages,
    allowedTargets: [r'^lib/app/ui_kit/'],
  ),
  _ImportRule(
    name: 'view',
    filePattern: r'^lib/app/features/(?<feature>[^/]+)/views/',
    allowedPackages: _kitPackages,
    allowedTargets: [
      r'^lib/app/ui_kit/',
      r'^lib/i18n/',
      r'^lib/app/features/{feature}/(?:models|views)/',
    ],
  ),
  _ImportRule(
    name: 'widgetbook',
    filePattern: r'^\.\./widgetbook/lib/',
    allowedPackages: {
      'flutter',
      'material_ui',
      'widgetbook',
      'widgetbook_annotation',
    },
    allowedTargets: [
      r'^\.\./widgetbook/lib/',
      r'^lib/app/ui_kit/',
      r'^lib/i18n/',
      r'^lib/app/features/[^/]+/(?:views|models)/',
    ],
    forbiddenTargets: [r'^package:flutter/material\.dart$'],
  ),
];

const forbiddenReaches = [
  _ForbiddenReach('lib/app/ui_kit/foundations/', 'lib/app/ui_kit/components/'),
];

const allowedDartLibraries = {
  'async',
  'collection',
  'convert',
  'math',
  'typed_data',
  'ui',
};

final _bannedWidgetbookApiPattern = RegExp(
  r'\b(Widgetbook\.material|MaterialThemeAddon|DeviceFrameAddon)\b',
);

List<String> findBannedWidgetbookApis(Map<String, String> sourcesByPath) => [
  for (final entry in sourcesByPath.entries)
    if (entry.key.replaceAll(r'\', '/').startsWith('$widgetbookLibrary/'))
      for (final match in _bannedWidgetbookApiPattern.allMatches(
        stripCommentsAndStrings(entry.value),
      ))
        '${entry.key} uses ${match.group(1)}',
];

List<String> findImportViolations(Map<String, String> sourcesByPath) {
  final violations = <String>[];
  for (final entry in sourcesByPath.entries) {
    final path = entry.key.replaceAll(r'\', '/');
    final applicable = _ruleFor(path);
    if (applicable == null) {
      continue;
    }
    final (rule, fileMatch) = applicable;
    for (final target in directiveTargets(entry.value)) {
      final reason = _violationReason(path, target, rule, fileMatch);
      if (reason != null) {
        violations.add('$path imports $target: $reason');
      }
    }
  }
  return violations;
}

(_ImportRule, RegExpMatch)? _ruleFor(String path) {
  for (final rule in importRules) {
    final match = RegExp(rule.filePattern).firstMatch(path);
    if (match != null) {
      return (rule, match);
    }
  }
  return null;
}

String? _violationReason(
  String path,
  String target,
  _ImportRule rule,
  RegExpMatch fileMatch,
) {
  final resolved = resolveImport(path, target);
  if (rule.forbiddenTargets.any(
    (pattern) => RegExp(pattern).hasMatch(resolved),
  )) {
    return 'import is forbidden (${rule.name})';
  }
  if (resolved.startsWith('dart:')) {
    return allowedDartLibraries.contains(resolved.substring('dart:'.length))
        ? null
        : 'dart library is not allowed (${rule.name})';
  }
  if (resolved.startsWith('package:')) {
    final packageName = resolved.substring('package:'.length).split('/').first;
    return rule.allowedPackages.contains(packageName)
        ? null
        : 'package is not allowed (${rule.name})';
  }
  final allowed = rule.allowedTargets.any(
    (pattern) => RegExp(_expandFeature(pattern, fileMatch)).hasMatch(resolved),
  );
  if (!allowed) {
    return 'reaches $resolved outside the allowed paths (${rule.name})';
  }
  final forbiddenReach = forbiddenReaches.any(
    (reach) =>
        path.startsWith(reach.fromDirectory) &&
        resolved.startsWith(reach.toDirectory),
  );
  return forbiddenReach ? 'reaches $resolved from a lower layer' : null;
}

String _expandFeature(String pattern, RegExpMatch fileMatch) =>
    pattern.contains('{feature}')
    ? pattern.replaceAll(
        '{feature}',
        RegExp.escape(fileMatch.namedGroup('feature')!),
      )
    : pattern;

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
const _viewFile = 'lib/app/features/list/views/example.dart';
const _widgetbookFile = '../widgetbook/lib/use_cases/components/example.dart';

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
  _Example.importing('package:app/i18n/strings.g.dart', path: _componentsFile),
  _Example.importing(
    'package:hooks_riverpod/hooks_riverpod.dart',
    path: _componentsFile,
  ),
  _Example.importing(
    'package:auto_route/auto_route.dart',
    path: _componentsFile,
  ),
  _Example.importing(
    'package:material_symbols_icons/symbols.dart',
    path: _componentsFile,
  ),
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
  _Example.importing(
    'package:material_symbols_icons/symbols.dart',
    path: 'lib/app/ui_kit/foundations/app_symbols.dart',
  ),
];

final _viewForbiddenExamples = [
  _Example.importing('../widgets/item_row.dart', path: _viewFile),
  _Example.importing(
    'package:app/app/features/settings/providers/x_provider.dart',
    path: _viewFile,
  ),
  _Example.importing(
    'package:app/app/core/widgets/api_error_dialog_listener.dart',
    path: _viewFile,
  ),
  _Example.importing(
    'package:app/app/core/database/app_database_provider.dart',
    path: _viewFile,
  ),
  _Example.importing(
    'package:app/app/features/settings/models/x.dart',
    path: _viewFile,
  ),
  _Example.importing(
    'package:app/app/features/settings/views/x.dart',
    path: _viewFile,
  ),
  _Example.importing(
    'package:app/app/features/list/views/../widgets/y.dart',
    path: _viewFile,
  ),
  _Example.importing(
    'package:hooks_riverpod/hooks_riverpod.dart',
    path: _viewFile,
  ),
  _Example.importing('package:dio/dio.dart', path: _viewFile),
  _Example.importing(
    'package:material_symbols_icons/symbols.dart',
    path: _viewFile,
  ),
];

final _viewAllowedExamples = [
  _Example.importing(
    'package:app/app/ui_kit/foundations/app_spacing.dart',
    path: _viewFile,
  ),
  _Example.importing('../models/item.dart', path: _viewFile),
  _Example.importing('item_row_view.dart', path: _viewFile),
  _Example.importing('package:app/i18n/strings.g.dart', path: _viewFile),
  _Example.importing(
    'package:flutter_hooks/flutter_hooks.dart',
    path: _viewFile,
  ),
  _Example.importing('package:flutter_svg/flutter_svg.dart', path: _viewFile),
  _Example.importing('package:material_ui/material_ui.dart', path: _viewFile),
  const _Example(
    'the ui kit and its models',
    "import 'package:app/app/ui_kit/foundations/app_spacing.dart';\n"
        "import '../models/item.dart';",
    path: 'lib/app/features/list/views/x.dart',
  ),
];

final _widgetbookForbiddenExamples = [
  _Example.importing(
    'package:app/app/core/sync/sync_core.dart',
    path: _widgetbookFile,
  ),
  _Example.importing(
    'package:app/app/features/settings/widgets/settings_row.dart',
    path: _widgetbookFile,
  ),
  _Example.importing(
    'package:app/app/features/settings/providers/x_provider.dart',
    path: _widgetbookFile,
  ),
  _Example.importing(
    'package:hooks_riverpod/hooks_riverpod.dart',
    path: _widgetbookFile,
  ),
  _Example.importing(
    'package:flutter_hooks/flutter_hooks.dart',
    path: _widgetbookFile,
  ),
  _Example.importing('dart:io', path: _widgetbookFile),
  _Example.importing('../../../../app/lib/main.dart', path: _widgetbookFile),
  _Example.importing('package:flutter/material.dart', path: _widgetbookFile),
];

final _widgetbookAllowedExamples = [
  _Example.importing(
    'package:widgetbook/widgetbook.dart',
    path: _widgetbookFile,
  ),
  _Example.importing(
    'package:widgetbook_annotation/widgetbook_annotation.dart',
    path: _widgetbookFile,
  ),
  _Example.importing(
    'package:material_ui/material_ui.dart',
    path: _widgetbookFile,
  ),
  _Example.importing('package:flutter/services.dart', path: _widgetbookFile),
  _Example.importing('package:flutter/widgets.dart', path: _widgetbookFile),
  _Example.importing(
    'package:app/app/ui_kit/components/round_icon_button.dart',
    path: _widgetbookFile,
  ),
  _Example.importing('package:app/i18n/strings.g.dart', path: _widgetbookFile),
  _Example.importing(
    'package:app/app/features/list/views/x.dart',
    path: _widgetbookFile,
  ),
  _Example.importing(
    'package:app/app/features/list/models/x.dart',
    path: _widgetbookFile,
  ),
  _Example.importing(
    'package:murmli_widgetbook/addons/app_locale_addon.dart',
    path: _widgetbookFile,
  ),
  _Example.importing('../../support/icon_choices.dart', path: _widgetbookFile),
  _Example.importing('dart:async', path: _widgetbookFile),
];

final _forbiddenBySubject = {
  'a ui kit file': _forbiddenExamples,
  'a view': _viewForbiddenExamples,
  'a widgetbook file': _widgetbookForbiddenExamples,
};

final _allowedBySubject = {
  'a ui kit file': _allowedExamples,
  'a view': _viewAllowedExamples,
  'a widgetbook file': _widgetbookAllowedExamples,
};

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

final _bannedApiExamples = [
  const _Example(
    'Widgetbook.material',
    'final book = Widgetbook.material(directories: directories);',
    path: _widgetbookFile,
  ),
  const _Example(
    'MaterialThemeAddon',
    'final addon = MaterialThemeAddon(themes: themes);',
    path: _widgetbookFile,
  ),
  const _Example(
    'DeviceFrameAddon',
    'final addon = DeviceFrameAddon(devices: devices);',
    path: _widgetbookFile,
  ),
];

final _unbannedApiExamples = [
  const _Example(
    'a comment',
    '// Widgetbook.material and MaterialThemeAddon are banned',
    path: _widgetbookFile,
  ),
  const _Example(
    'a string literal',
    "const text = 'DeviceFrameAddon';",
    path: _widgetbookFile,
  ),
];

void main() {
  group('import boundaries', () {
    test('the ui kit, views and the widgetbook import only allowed files', () {
      final sources = readSources(['lib', widgetbookLibrary]);

      expect(sources.keys, anyElement(startsWith('lib/app/ui_kit/')));
      expect(
        sources.keys,
        anyElement(matches(r'^lib/app/features/[^/]+/views/')),
      );
      expect(sources.keys, anyElement(startsWith('$widgetbookLibrary/')));
      expect(findImportViolations(sources), isEmpty);
    });

    for (final entry in _forbiddenBySubject.entries) {
      for (final example in entry.value) {
        test('${entry.key} importing ${example.description} is reported', () {
          final violations = findImportViolations({
            example.path: example.source,
          });

          expect(violations, hasLength(1));
        });
      }
    }

    for (final entry in _allowedBySubject.entries) {
      for (final example in entry.value) {
        test(
          '${entry.key} importing ${example.description} is not reported',
          () {
            final violations = findImportViolations({
              example.path: example.source,
            });

            expect(violations, isEmpty);
          },
        );
      }
    }

    for (final example in _hiddenExamples) {
      test('an import inside ${example.description} is not reported', () {
        final violations = findImportViolations({example.path: example.source});

        expect(violations, isEmpty);
      });
    }

    test('the widgetbook uses none of the banned Material APIs', () {
      expect(
        findBannedWidgetbookApis(readSources([widgetbookLibrary])),
        isEmpty,
      );
    });

    for (final example in _bannedApiExamples) {
      test('a widgetbook file using ${example.description} is reported', () {
        final findings = findBannedWidgetbookApis({
          example.path: example.source,
        });

        expect(findings, hasLength(1));
        expect(findings.single, contains(example.description));
      });
    }

    for (final example in _unbannedApiExamples) {
      test(
        'a banned API name inside ${example.description} is not reported',
        () {
          final findings = findBannedWidgetbookApis({
            example.path: example.source,
          });

          expect(findings, isEmpty);
        },
      );
    }

    test('a ui kit file naming a banned widgetbook API is not scanned', () {
      final findings = findBannedWidgetbookApis({
        _componentsFile: 'final addon = DeviceFrameAddon(devices: devices);',
      });

      expect(findings, isEmpty);
    });

    test('a feature file outside views is not checked', () {
      final violations = findImportViolations({
        'lib/app/features/home/home_page.dart':
            "import 'package:dio/dio.dart';",
      });

      expect(violations, isEmpty);
    });

    test('windows path separators resolve like forward slashes', () {
      final violations = findImportViolations({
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
