import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

const _deniedDartLibraries = {'io', 'ffi'};

const _deniedPackageNames = {
  'hooks_riverpod',
  'flutter_riverpod',
  'riverpod',
  'riverpod_annotation',
  'drift',
  'drift_flutter',
  'dio',
  'retrofit',
  'auto_route',
  'sentry',
  'sentry_flutter',
  'flutter_secure_storage',
  'shared_preferences',
  'connectivity_plus',
  'talker',
  'talker_flutter',
  'talker_dio_logger',
  'talker_riverpod_logger',
  'sign_in_with_apple',
  'google_sign_in_android',
  'google_sign_in_platform_interface',
  'path_provider',
  'package_info_plus',
};

const _coreRoot = 'lib/app/core/';

final _deniedFeatureFolders = RegExp(
  r'^lib/app/features/[^/]+/(?:widgets|providers|data|sync)/',
);

List<String> findChainViolations(Map<String, String> sourcesByPath) {
  final violations = <String>[];
  final visited = <String>{};
  final pending = [
    for (final path in sourcesByPath.keys)
      if (path.startsWith('$widgetbookLibrary/')) [path],
  ];
  while (pending.isNotEmpty) {
    final chain = pending.removeLast();
    final path = chain.last;
    final source = sourcesByPath[path];
    if (source == null || !visited.add(path)) {
      continue;
    }
    for (final target in directiveTargets(source)) {
      final resolved = resolveImport(path, target);
      final reason = _denialReason(resolved);
      if (reason == null) {
        pending.add([...chain, resolved]);
      } else {
        violations.add('${[...chain, resolved].join(' -> ')}: $reason');
      }
    }
  }
  return violations;
}

String? _denialReason(String resolved) {
  if (resolved.startsWith('dart:')) {
    return _deniedDartLibraries.contains(resolved.substring('dart:'.length))
        ? 'dart library is not allowed in the widgetbook'
        : null;
  }
  if (resolved.startsWith('package:')) {
    final packageName = resolved.substring('package:'.length).split('/').first;
    return _deniedPackageNames.contains(packageName)
        ? 'package is not allowed in the widgetbook'
        : null;
  }
  if (resolved.startsWith(_coreRoot)) {
    return 'the widgetbook must not reach the core';
  }
  if (_deniedFeatureFolders.hasMatch(resolved)) {
    return 'the widgetbook must not reach widgets, providers, data or sync';
  }
  if (resolved.startsWith('../') &&
      !resolved.startsWith('$widgetbookLibrary/')) {
    return 'the path leaves the app and the widgetbook';
  }
  return null;
}

const _widgetbookFile = '../widgetbook/lib/use_cases/x.dart';
const _viewFile = 'lib/app/features/list/views/item_view.dart';

String _importing(String target) => "import '$target';";

class _ChainExample {
  const _ChainExample(this.description, this.sources, this.expectedInChain);

  final String description;
  final Map<String, String> sources;
  final List<String> expectedInChain;
}

final _reportedExamples = [
  _ChainExample(
    'a view that imports a feature widget',
    {
      _widgetbookFile: _importing(
        'package:app/app/features/list/views/item_view.dart',
      ),
      _viewFile: _importing('../widgets/item_row.dart'),
    },
    [_widgetbookFile, _viewFile, 'lib/app/features/list/widgets/item_row.dart'],
  ),
  _ChainExample(
    'a view that imports core sync',
    {
      _widgetbookFile: _importing(
        'package:app/app/features/list/views/item_view.dart',
      ),
      _viewFile: _importing('package:app/app/core/sync/sync_core.dart'),
    },
    [_widgetbookFile, _viewFile, 'lib/app/core/sync/sync_core.dart'],
  ),
  _ChainExample(
    'a view that imports hooks_riverpod',
    {
      _widgetbookFile: _importing(
        'package:app/app/features/list/views/item_view.dart',
      ),
      _viewFile: _importing('package:hooks_riverpod/hooks_riverpod.dart'),
    },
    [_widgetbookFile, _viewFile, 'package:hooks_riverpod/hooks_riverpod.dart'],
  ),
  _ChainExample(
    'a foundations file that imports dart:io',
    {
      _widgetbookFile: _importing('package:app/app/ui_kit/foundations/x.dart'),
      'lib/app/ui_kit/foundations/x.dart': _importing('dart:io'),
    },
    [_widgetbookFile, 'lib/app/ui_kit/foundations/x.dart', 'dart:io'],
  ),
  _ChainExample(
    'a relative path that leaves both projects',
    {_widgetbookFile: _importing('../../../app/lib/y.dart')},
    [_widgetbookFile, '../app/lib/y.dart'],
  ),
];

const _requiredDeniedPackages = [
  'hooks_riverpod',
  'flutter_riverpod',
  'riverpod',
  'riverpod_annotation',
  'drift',
  'drift_flutter',
  'dio',
  'retrofit',
  'auto_route',
  'sentry',
  'sentry_flutter',
  'flutter_secure_storage',
  'shared_preferences',
  'connectivity_plus',
  'talker',
  'talker_flutter',
  'talker_dio_logger',
  'talker_riverpod_logger',
  'sign_in_with_apple',
  'google_sign_in_android',
  'google_sign_in_platform_interface',
  'path_provider',
  'package_info_plus',
];

const _allowedViewSources = {
  _widgetbookFile:
      "import 'package:app/app/features/list/views/item_view.dart';",
  _viewFile:
      "import 'package:app/app/ui_kit/foundations/app_colors.dart';\n"
      "import 'package:material_ui/material_ui.dart';",
};

void main() {
  group('widgetbook dependency chain', () {
    test('the widgetbook reaches no core, feature state, plugin or io', () {
      final sources = readSources(['lib', widgetbookLibrary]);

      expect(sources.keys, anyElement(startsWith('$widgetbookLibrary/')));
      expect(findChainViolations(sources), isEmpty);
    });

    for (final example in _reportedExamples) {
      test('${example.description} is reported with its whole chain', () {
        final violations = findChainViolations(example.sources);

        expect(violations, hasLength(1));
        expect(
          violations.single,
          contains(example.expectedInChain.join(' -> ')),
        );
      });
    }

    for (final package in _requiredDeniedPackages) {
      test('a view importing package:$package is reported', () {
        final violations = findChainViolations({
          _widgetbookFile: _importing(
            'package:app/app/features/list/views/item_view.dart',
          ),
          _viewFile: _importing('package:$package/$package.dart'),
        });

        expect(violations, hasLength(1));
        expect(violations.single, contains('package:$package/$package.dart'));
      });
    }

    for (final folder in ['widgets', 'providers', 'data', 'sync']) {
      test('a view reaching the $folder folder of a feature is reported', () {
        final violations = findChainViolations({
          _widgetbookFile: _importing(
            'package:app/app/features/list/views/item_view.dart',
          ),
          _viewFile: _importing(
            'package:app/app/features/other/$folder/x.dart',
          ),
        });

        expect(violations, hasLength(1));
      });
    }

    test('dart:ffi in a transitive file is reported', () {
      final violations = findChainViolations({
        _widgetbookFile: _importing(
          'package:app/app/ui_kit/foundations/x.dart',
        ),
        'lib/app/ui_kit/foundations/x.dart': _importing('dart:ffi'),
      });

      expect(violations, hasLength(1));
    });

    test('a view with ui kit and material imports is not reported', () {
      expect(findChainViolations(_allowedViewSources), isEmpty);
    });

    test('models and views of a feature are followed without a report', () {
      final violations = findChainViolations({
        _widgetbookFile: _importing(
          'package:app/app/features/list/views/item_view.dart',
        ),
        _viewFile: _importing('../models/item.dart'),
        'lib/app/features/list/models/item.dart': _importing('dart:async'),
      });

      expect(violations, isEmpty);
    });

    test('an import cycle between widgetbook files terminates', () {
      final violations = findChainViolations({
        '../widgetbook/lib/a.dart': _importing('b.dart'),
        '../widgetbook/lib/b.dart': _importing('a.dart'),
      });

      expect(violations, isEmpty);
    });

    test(
      'a generated widgetbook file that is not in the map ends the chain',
      () {
        final violations = findChainViolations({
          '../widgetbook/lib/main.dart': _importing('main.directories.g.dart'),
        });

        expect(violations, isEmpty);
      },
    );

    test('a denied import in a file no widgetbook file reaches is ignored', () {
      final violations = findChainViolations({
        _widgetbookFile: _importing('package:material_ui/material_ui.dart'),
        _viewFile: _importing('package:hooks_riverpod/hooks_riverpod.dart'),
      });

      expect(violations, isEmpty);
    });
  });
}
