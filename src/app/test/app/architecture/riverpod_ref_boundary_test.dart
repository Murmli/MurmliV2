import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

const featuresRoot = 'lib/app/features/';

const allowedAreas = {'widgets', 'providers'};

const viewsArea = 'views';

const riverpodPackages = {
  'hooks_riverpod',
  'flutter_riverpod',
  'riverpod',
  'riverpod_annotation',
};

final _refToken = RegExp(r'\b(?:WidgetRef|Ref|ref)\b');

final _restrictedViewTarget = RegExp(
  r'^lib/app/features/[^/]+/(?:widgets|providers)/',
);

List<String> findRefViolations(Map<String, String> sourcesByPath) {
  final violations = <String>[];
  for (final entry in sourcesByPath.entries) {
    final path = entry.key.replaceAll(r'\', '/');
    if (!path.startsWith(featuresRoot)) {
      continue;
    }
    final area = _areaOf(path);
    if (allowedAreas.contains(area)) {
      continue;
    }
    for (final target in directiveTargets(entry.value)) {
      if (target.startsWith('package:') &&
          riverpodPackages.contains(
            target.substring('package:'.length).split('/').first,
          )) {
        violations.add(
          '$path imports $target: riverpod outside widgets and providers',
        );
      } else if (area == viewsArea &&
          _restrictedViewTarget.hasMatch(resolveImport(path, target))) {
        violations.add(
          '$path imports $target: a view must not import widgets or providers',
        );
      }
    }
    for (final match in _refToken.allMatches(
      stripCommentsAndStrings(entry.value),
    )) {
      violations.add(
        '$path uses ${match.group(0)}: ref outside widgets and providers',
      );
    }
  }
  return violations;
}

String? _areaOf(String path) {
  final segments = path.substring(featuresRoot.length).split('/');
  return segments.length >= 3 ? segments[1] : null;
}

class _Example {
  const _Example(this.description, this.path, this.source);

  final String description;
  final String path;
  final String source;
}

const _reportedExamples = [
  _Example(
    'a page with a WidgetRef parameter',
    'lib/app/features/home/home_page.dart',
    'void build(WidgetRef value) {}',
  ),
  _Example(
    'a page importing hooks_riverpod',
    'lib/app/features/home/home_page.dart',
    "import 'package:hooks_riverpod/hooks_riverpod.dart';",
  ),
  _Example(
    'a tab page calling ref.watch',
    'lib/app/features/home/tabs/recipes_page.dart',
    'void build() { ref.watch(value); }',
  ),
  _Example(
    'a model with a Ref parameter',
    'lib/app/features/settings/models/x.dart',
    'void load(Ref value) {}',
  ),
  _Example(
    'a sync file importing riverpod_annotation',
    'lib/app/features/settings/sync/x.dart',
    "import 'package:riverpod_annotation/riverpod_annotation.dart';",
  ),
  _Example(
    'a data file using ref',
    'lib/app/features/list/data/x.dart',
    'final value = ref;',
  ),
  _Example(
    'a view with a WidgetRef parameter',
    'lib/app/features/list/views/x.dart',
    'void build(WidgetRef value) {}',
  ),
  _Example(
    'a view importing a widgets folder',
    'lib/app/features/list/views/x.dart',
    "import '../widgets/item_row.dart';",
  ),
  _Example(
    'a view importing a providers folder of another feature',
    'lib/app/features/list/views/x.dart',
    "import 'package:app/app/features/settings/providers/x_provider.dart';",
  ),
  _Example(
    'a page using ref inside a string interpolation',
    'lib/app/features/home/home_page.dart',
    r"final text = 'value ${ref.read(value)}';",
  ),
];

const _allowedExamples = [
  _Example(
    'a widget using WidgetRef and ref.watch',
    'lib/app/features/settings/widgets/x.dart',
    "import 'package:hooks_riverpod/hooks_riverpod.dart';\n"
        'void build(WidgetRef ref) { ref.watch(value); }',
  ),
  _Example(
    'a provider using Ref',
    'lib/app/features/settings/providers/x_provider.dart',
    "import 'package:riverpod_annotation/riverpod_annotation.dart';\n"
        'void load(Ref ref) {}',
  ),
  _Example(
    'a widget in a nested folder using ref',
    'lib/app/features/list/widgets/rows/x.dart',
    'void build(WidgetRef ref) { ref.read(value); }',
  ),
  _Example(
    'a page mentioning ref only in a comment and a string',
    'lib/app/features/home/home_page.dart',
    "// ref is not used here\n/// WidgetRef ref\nconst label = 'use ref and WidgetRef';",
  ),
  _Example(
    'identifiers containing ref as part of a word',
    'lib/app/features/home/home_page.dart',
    'final preference = prefix + refresh;',
  ),
  _Example(
    'a view importing the ui kit and its models',
    'lib/app/features/list/views/x.dart',
    "import 'package:app/app/ui_kit/foundations/app_spacing.dart';\n"
        "import '../models/item.dart';",
  ),
];

void main() {
  group('riverpod ref boundary', () {
    test('riverpod is used only in feature widgets and providers', () {
      final sources = readSources(['lib/app/features']);

      expect(sources, isNotEmpty);
      expect(findRefViolations(sources), isEmpty);
    });

    for (final example in _reportedExamples) {
      test('${example.description} is reported', () {
        final violations = findRefViolations({example.path: example.source});

        expect(violations, hasLength(1));
        expect(violations, everyElement(startsWith(example.path)));
      });
    }

    for (final example in _allowedExamples) {
      test('${example.description} is not reported', () {
        final violations = findRefViolations({example.path: example.source});

        expect(violations, isEmpty);
      });
    }
  });
}
