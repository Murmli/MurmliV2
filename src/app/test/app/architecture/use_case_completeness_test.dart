import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

const widgetBases = {
  'StatelessWidget',
  'StatefulWidget',
  'HookWidget',
  'StatefulHookWidget',
  'InheritedWidget',
  'AnimatedWidget',
  'ImplicitlyAnimatedWidget',
  'ProxyWidget',
  'InheritedModel',
  'InheritedNotifier',
  'ParentDataWidget',
  'LeafRenderObjectWidget',
  'SingleChildRenderObjectWidget',
  'MultiChildRenderObjectWidget',
  'Widget',
};

const allowedCatalogPaths = {'[Foundations]', '[Components]'};

final _featureCatalogPath = RegExp(r'^\[Features\]/[A-Z][a-z]*(?: [a-z]+)*$');

final _featureViewPath = RegExp(r'^lib/app/features/[a-z_]+/views/');

Map<String, String> onlyFeatureViews(Map<String, String> sources) => {
  for (final entry in sources.entries)
    if (_featureViewPath.hasMatch(entry.key.replaceAll(r'\', '/')))
      entry.key: entry.value,
};

final _classPattern = RegExp(
  r'((?:\b(?:abstract|base|final|sealed|interface)\s+)*)\bclass\s+([A-Z]\w*)(?:\s*<[^{]*?>)?\s+extends\s+([A-Za-z_]\w*)',
);
final _uninstantiableModifier = RegExp(r'\b(?:abstract|sealed)\b');
final _useCasePattern = RegExp(r'@(?:\w+\s*\.\s*)?UseCase\s*\(');
final _typeArgument = RegExp(r'\btype\s*:\s*([A-Za-z_]\w*)');
final _pathArgument = RegExp(r'\bpath\s*:');
final _pathLiteral = RegExp(r'''\bpath\s*:\s*['"]([^'"]*)['"]''');

class _ComponentClass {
  const _ComponentClass(this.name, this.base, {required this.isAbstract});

  final String name;
  final String base;
  final bool isAbstract;
}

List<String> findMissingUseCases({
  required Map<String, String> components,
  required Map<String, String> catalog,
}) {
  final violations = <String>[];
  final coveredTypes = <String>{};
  for (final entry in catalog.entries) {
    final path = entry.key.replaceAll(r'\', '/');
    for (final annotation in _useCaseAnnotations(entry.value)) {
      final type = _typeArgument.firstMatch(annotation.code)?.group(1);
      if (type != null) {
        coveredTypes.add(type);
      }
      violations.addAll(_pathViolations(path, annotation));
    }
  }
  final classesByPath = {
    for (final entry in components.entries)
      entry.key.replaceAll(r'\', '/'): _classesOf(
        stripCommentsAndStrings(entry.value),
      ),
  };
  final widgetNames = _widgetClassNames([
    for (final classes in classesByPath.values) ...classes,
  ]);
  for (final entry in classesByPath.entries) {
    for (final componentClass in entry.value) {
      if (!componentClass.isAbstract &&
          widgetNames.contains(componentClass.name) &&
          !coveredTypes.contains(componentClass.name)) {
        violations.add(
          '${componentClass.name} in ${entry.key} has no @UseCase',
        );
      }
    }
  }
  return violations;
}

List<_ComponentClass> _classesOf(String code) => [
  for (final match in _classPattern.allMatches(code))
    _ComponentClass(
      match.group(2)!,
      match.group(3)!,
      isAbstract: _uninstantiableModifier.hasMatch(match.group(1)!),
    ),
];

Set<String> _widgetClassNames(List<_ComponentClass> classes) {
  final widgetNames = <String>{};
  var grew = true;
  while (grew) {
    grew = false;
    for (final componentClass in classes) {
      final extendsWidget =
          widgetBases.contains(componentClass.base) ||
          widgetNames.contains(componentClass.base);
      if (extendsWidget && widgetNames.add(componentClass.name)) {
        grew = true;
      }
    }
  }
  return widgetNames;
}

class _UseCaseAnnotation {
  const _UseCaseAnnotation({required this.code, required this.withStrings});

  final String code;
  final String withStrings;
}

List<_UseCaseAnnotation> _useCaseAnnotations(String source) {
  final code = stripCommentsAndStrings(source);
  final withStrings = stripComments(source);
  return [
    for (final match in _useCasePattern.allMatches(code))
      _annotationAt(code, withStrings, match.end),
  ];
}

_UseCaseAnnotation _annotationAt(String code, String withStrings, int start) {
  var depth = 1;
  var end = start;
  while (end < code.length && depth > 0) {
    final character = code[end];
    if (character == '(') {
      depth++;
    } else if (character == ')') {
      depth--;
    }
    end++;
  }
  return _UseCaseAnnotation(
    code: code.substring(start, end),
    withStrings: withStrings.substring(start, end),
  );
}

List<String> _pathViolations(String file, _UseCaseAnnotation annotation) {
  if (!_pathArgument.hasMatch(annotation.code)) {
    return ['$file: @UseCase without path'];
  }
  final value =
      _pathLiteral.firstMatch(annotation.withStrings)?.group(1) ??
      '<not a string literal>';
  return allowedCatalogPaths.contains(value) ||
          _featureCatalogPath.hasMatch(value)
      ? const []
      : [
          '$file: @UseCase path $value is not one of '
              '$allowedCatalogPaths or [Features]/<Feature>',
        ];
}

const _componentFile = 'lib/app/ui_kit/components/badge.dart';
const _catalogFile =
    '../widgetbook/lib/use_cases/components/badge_use_cases.dart';

class _MissingExample {
  const _MissingExample(this.description, this.component, this.className);

  final String description;
  final String component;
  final String className;
}

class _Example {
  const _Example(this.description, this.source);

  final String description;
  final String source;
}

const _addedWidgetBases = [
  'AnimatedWidget',
  'ImplicitlyAnimatedWidget',
  'ProxyWidget',
  'InheritedModel',
  'InheritedNotifier',
  'ParentDataWidget',
  'LeafRenderObjectWidget',
  'SingleChildRenderObjectWidget',
  'MultiChildRenderObjectWidget',
  'Widget',
];

const _modifiedMissingExamples = [
  _MissingExample(
    'a final widget without use case',
    'final class Badge extends StatelessWidget {}',
    'Badge',
  ),
  _MissingExample(
    'a base widget without use case',
    'base class Badge extends StatelessWidget {}',
    'Badge',
  ),
  _MissingExample(
    'an interface widget without use case',
    'interface class Badge extends StatelessWidget {}',
    'Badge',
  ),
  _MissingExample(
    'a widget below a sealed intermediate class without use case',
    'sealed class BaseBadge extends StatelessWidget {}\n'
        'final class Badge extends BaseBadge {}',
    'Badge',
  ),
];

const _modifiedHiddenExamples = [
  _Example('a sealed widget', 'sealed class Badge extends StatelessWidget {}'),
  _Example(
    'an abstract final widget',
    'abstract final class Badge extends StatelessWidget {}',
  ),
  _Example(
    'an abstract base widget',
    'abstract base class Badge extends StatelessWidget {}',
  ),
  _Example(
    'an abstract interface widget',
    'abstract interface class Badge extends StatelessWidget {}',
  ),
];

const _missingExamples = [
  _MissingExample(
    'a stateless widget without use case',
    'class Badge extends StatelessWidget {}',
    'Badge',
  ),
  _MissingExample(
    'a stateful widget without use case',
    'class Badge extends StatefulWidget {}',
    'Badge',
  ),
  _MissingExample(
    'a hook widget without use case',
    'class Badge extends HookWidget {}',
    'Badge',
  ),
  _MissingExample(
    'a generic widget without use case',
    'class Badge<T> extends StatelessWidget {}',
    'Badge',
  ),
  _MissingExample(
    'a generic widget with a bound without use case',
    'class Badge<T extends Object> extends StatelessWidget {}',
    'Badge',
  ),
  _MissingExample(
    'a widget that spreads its declaration over lines',
    'class Badge\n    extends StatelessWidget {}',
    'Badge',
  ),
  _MissingExample(
    'a widget through an abstract intermediate class',
    'abstract class BaseBadge extends StatelessWidget {}\n'
        'class Badge extends BaseBadge {}',
    'Badge',
  ),
];

const _hiddenClassExamples = [
  _Example('a private widget', 'class _Badge extends StatelessWidget {}'),
  _Example(
    'an abstract widget',
    'abstract class Badge extends StatelessWidget {}',
  ),
  _Example('a class that is no widget', 'class Badge extends Object {}'),
  _Example('a class without a base', 'class Badge {}'),
  _Example(
    'a widget named in a comment',
    '// class Badge extends StatelessWidget {}',
  ),
  _Example(
    'a widget named in a string',
    "const text = 'class Badge extends StatelessWidget {}';",
  ),
];

const _invalidPathExamples = [
  _Example(
    'a use case without a path',
    "@UseCase(name: 'Default', type: Badge)",
  ),
  _Example(
    'a use case with a lower case path',
    "@UseCase(name: 'Default', type: Badge, path: 'components')",
  ),
  _Example(
    'a use case with another bracketed path',
    "@UseCase(name: 'Default', type: Badge, path: '[Features]')",
  ),
  _Example(
    'a use case with a feature category without a feature',
    "@UseCase(name: 'Default', type: Badge, path: '[Features]/')",
  ),
  _Example(
    'a use case with a lower case feature',
    "@UseCase(name: 'Default', type: Badge, path: '[Features]/shopping list')",
  ),
  _Example(
    'a use case with a nested folder under a feature',
    "@UseCase(name: 'Default', type: Badge, "
        "path: '[Features]/Shopping list/Rows')",
  ),
  _Example(
    'a use case with a path that is no literal',
    "@UseCase(name: 'Default', type: Badge, path: componentsPath)",
  ),
];

const _coveredAnnotations = [
  _Example(
    'an annotation with an alias',
    "@widgetbook.UseCase(name: 'Default', type: Badge, path: '[Components]')",
  ),
  _Example(
    'an annotation without an alias',
    "@UseCase(name: 'Default', type: Badge, path: '[Components]')",
  ),
  _Example(
    'an annotation for the foundations',
    "@UseCase(name: 'Default', type: Badge, path: '[Foundations]')",
  ),
  _Example(
    'an annotation for a feature',
    "@UseCase(name: 'Default', type: Badge, path: '[Features]/Shopping list')",
  ),
  _Example(
    'an annotation with a parenthesis in its name',
    "@UseCase(name: 'Open (draft', type: Badge, path: '[Components]')",
  ),
  _Example(
    'an annotation over several lines',
    "@widgetbook.UseCase(\n  name: 'Default',\n  type: Badge,\n"
        "  path: '[Components]',\n)",
  ),
];

Map<String, String> _component(String source) => {_componentFile: source};

Map<String, String> _catalog(String source) => {_catalogFile: source};

void main() {
  group('use case completeness', () {
    test('every kit component and feature view has a use case in an '
        'allowed path', () {
      final kitComponents = readSources(['lib/app/ui_kit/components']);
      final featureViews = onlyFeatureViews(readSources(['lib/app/features']));
      final components = {...kitComponents, ...featureViews};
      final catalog = readSources([widgetbookLibrary]);

      expect(
        kitComponents.keys,
        anyElement(startsWith('lib/app/ui_kit/components/')),
      );
      expect(featureViews.keys, anyElement(contains('/views/')));
      expect(catalog.keys, anyElement(startsWith('$widgetbookLibrary/')));
      expect(
        findMissingUseCases(components: components, catalog: catalog),
        isEmpty,
      );
    });

    for (final example in _missingExamples) {
      test('${example.description} is reported', () {
        final violations = findMissingUseCases(
          components: _component(example.component),
          catalog: _catalog(''),
        );

        expect(violations, [
          '${example.className} in $_componentFile has no @UseCase',
        ]);
      });
    }

    for (final base in _addedWidgetBases) {
      test('a widget extending $base without use case is reported', () {
        final violations = findMissingUseCases(
          components: _component('class Badge extends $base {}'),
          catalog: _catalog(''),
        );

        expect(violations, ['Badge in $_componentFile has no @UseCase']);
      });
    }

    for (final example in _modifiedMissingExamples) {
      test('${example.description} is reported', () {
        final violations = findMissingUseCases(
          components: _component(example.component),
          catalog: _catalog(''),
        );

        expect(violations, [
          '${example.className} in $_componentFile has no @UseCase',
        ]);
      });
    }

    for (final example in _modifiedHiddenExamples) {
      test('${example.description} needs no use case', () {
        final violations = findMissingUseCases(
          components: _component(example.source),
          catalog: _catalog(''),
        );

        expect(violations, isEmpty);
      });
    }

    for (final example in _hiddenClassExamples) {
      test('${example.description} needs no use case', () {
        final violations = findMissingUseCases(
          components: _component(example.source),
          catalog: _catalog(''),
        );

        expect(violations, isEmpty);
      });
    }

    for (final example in _coveredAnnotations) {
      test('${example.description} covers its component', () {
        final violations = findMissingUseCases(
          components: _component('class Badge extends StatelessWidget {}'),
          catalog: _catalog(example.source),
        );

        expect(violations, isEmpty);
      });
    }

    test('a type named only in a comment does not cover the component', () {
      final violations = findMissingUseCases(
        components: _component('class Badge extends StatelessWidget {}'),
        catalog: _catalog("// @UseCase(name: 'Default', type: Badge)"),
      );

      expect(violations, hasLength(1));
    });

    test('a type named only in a string does not cover the component', () {
      final violations = findMissingUseCases(
        components: _component('class Badge extends StatelessWidget {}'),
        catalog: _catalog(
          "const text = '@UseCase(name: \"Default\", type: Badge)';",
        ),
      );

      expect(violations, hasLength(1));
    });

    test('a use case for the base class does not cover its subclass', () {
      final violations = findMissingUseCases(
        components: _component(
          'class BaseBadge extends StatelessWidget {}\n'
          'class Badge extends BaseBadge {}',
        ),
        catalog: _catalog(
          "@UseCase(name: 'Default', type: BaseBadge, path: '[Components]')",
        ),
      );

      expect(violations, ['Badge in $_componentFile has no @UseCase']);
    });

    test('a widget extending a base class from another file is reported', () {
      final violations = findMissingUseCases(
        components: {
          'lib/app/ui_kit/components/base_badge.dart':
              'abstract class BaseBadge extends StatelessWidget {}',
          _componentFile: 'class Badge extends BaseBadge {}',
        },
        catalog: _catalog(''),
      );

      expect(violations, ['Badge in $_componentFile has no @UseCase']);
    });

    for (final example in _invalidPathExamples) {
      test('${example.description} is reported', () {
        final violations = findMissingUseCases(
          components: _component('class Badge extends StatelessWidget {}'),
          catalog: _catalog(example.source),
        );

        expect(violations, hasLength(1));
        expect(violations.single, startsWith('$_catalogFile: @UseCase'));
      });
    }

    test(
      'a widget under a feature views folder without use case is reported',
      () {
        const viewFile = 'lib/app/features/list/views/row.dart';
        final violations = findMissingUseCases(
          components: onlyFeatureViews({
            viewFile: 'class Row extends StatelessWidget {}',
          }),
          catalog: _catalog(''),
        );

        expect(violations, ['Row in $viewFile has no @UseCase']);
      },
    );

    test('a widget under a feature widgets folder is not checked', () {
      final checked = onlyFeatureViews({
        'lib/app/features/list/widgets/row.dart':
            'class Row extends StatelessWidget {}',
        'lib/app/features/list/models/item.dart': 'class Item {}',
        'lib/app/features/list/views/items/row.dart':
            'class Row extends StatelessWidget {}',
      });

      expect(checked.keys, ['lib/app/features/list/views/items/row.dart']);
    });

    test('a use case path is checked in every catalog file', () {
      final violations = findMissingUseCases(
        components: const {},
        catalog: {
          '../widgetbook/lib/use_cases/foundations/colors.dart': "@UseCase(name: 'Default', type: AppColors, path: '[Foundations]')",
          _catalogFile: "@UseCase(name: 'Default', type: Badge, path: 'x')",
        },
      );

      expect(violations, hasLength(1));
      expect(violations.single, contains(_catalogFile));
    });
  });
}
