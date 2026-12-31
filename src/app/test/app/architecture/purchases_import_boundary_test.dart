import 'package:flutter_test/flutter_test.dart';

import '../../helpers/source_files.dart';

const allowedRootByPackage = {
  'purchases_flutter': 'lib/app/core/purchases/',
  'purchases_ui_flutter': 'lib/app/features/credits/widgets/subscription/',
};

List<String> findPurchasesImportViolations(Map<String, String> sourcesByPath) {
  final violations = <String>[];
  for (final MapEntry(key: path, value: source) in sourcesByPath.entries) {
    for (final target in directiveTargets(source)) {
      for (final MapEntry(key: package, value: allowedRoot)
          in allowedRootByPackage.entries) {
        if (target.startsWith('package:$package/') &&
            !path.startsWith(allowedRoot)) {
          violations.add('$path imports $target outside $allowedRoot');
        }
      }
    }
  }
  return violations;
}

const _sdkImport = "import 'package:purchases_flutter/purchases_flutter.dart';";
const _uiImport =
    "import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';";

const _reportedExamples = [
  (
    'the SDK in a feature',
    'lib/app/features/credits/widgets/x.dart',
    _sdkImport,
  ),
  ('the SDK in another core folder', 'lib/app/core/sync/x.dart', _sdkImport),
  (
    'the SDK in a page that may show its interfaces',
    'lib/app/features/credits/widgets/subscription/x.dart',
    _sdkImport,
  ),
  (
    'the interfaces next to the SDK',
    'lib/app/core/purchases/x.dart',
    _uiImport,
  ),
  (
    'an export of the interfaces',
    'lib/app/features/settings/widgets/x.dart',
    "export 'package:purchases_ui_flutter/purchases_ui_flutter.dart';",
  ),
];

const _allowedExamples = [
  ('the SDK in its folder', 'lib/app/core/purchases/sdk/x.dart', _sdkImport),
  (
    'the interfaces in the pages of the subscription',
    'lib/app/features/credits/widgets/subscription/x.dart',
    _uiImport,
  ),
  ('a commented import', 'lib/app/core/sync/x.dart', '// $_sdkImport'),
];

void main() {
  group('purchases import boundary', () {
    test('only the allowed folders import the purchases packages', () {
      final sources = readSources(['lib']);

      expect(
        sources.keys,
        anyElement(startsWith(allowedRootByPackage['purchases_flutter']!)),
      );
      expect(findPurchasesImportViolations(sources), isEmpty);
    });

    for (final (description, path, source) in _reportedExamples) {
      test('$description is reported', () {
        expect(findPurchasesImportViolations({path: source}), hasLength(1));
      });
    }

    for (final (description, path, source) in _allowedExamples) {
      test('$description is not reported', () {
        expect(findPurchasesImportViolations({path: source}), isEmpty);
      });
    }
  });
}
