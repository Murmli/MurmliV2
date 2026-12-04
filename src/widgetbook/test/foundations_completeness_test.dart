import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

List<String> _names(String path, RegExp pattern) => pattern
    .allMatches(
      File('../app/lib/app/ui_kit/foundations/$path').readAsStringSync(),
    )
    .map((match) => match.group(1)!)
    .toList();

bool _isUsed(String className, String name, String pagesSource) =>
    RegExp('$className\\.$name(?![A-Za-z0-9_\$])').hasMatch(pagesSource);

void main() {
  final appColorsNames = _names(
    'app_colors.dart',
    RegExp(r'^\s*final (?:Color|List<BoxShadow>) (\w+);', multiLine: true),
  );
  final typographyNames = _names(
    'app_typography.dart',
    RegExp(r'^\s*static const (\w+) = TextStyle\(', multiLine: true),
  );
  final spacingSource = File(
    '../app/lib/app/ui_kit/foundations/app_spacing.dart',
  ).readAsStringSync();
  final spacingDeclarations = RegExp(
    r'abstract final class AppSpacing \{(.*?)\n\}',
    dotAll: true,
  ).firstMatch(spacingSource)!.group(1)!;
  final radiusDeclarations = RegExp(
    r'abstract final class AppRadius \{(.*?)\n\}',
    dotAll: true,
  ).firstMatch(spacingSource)!.group(1)!;
  final constantDeclaration = RegExp(
    r'^\s*static const double (\w+)',
    multiLine: true,
  );
  final spacingNames = constantDeclaration
      .allMatches(spacingDeclarations)
      .map((match) => match.group(1)!)
      .toList();
  final radiusNames = constantDeclaration
      .allMatches(radiusDeclarations)
      .map((match) => match.group(1)!)
      .toList();
  final pagesSource = Directory('lib/use_cases/foundations')
      .listSync(recursive: true)
      .whereType<File>()
      .map((file) => file.readAsStringSync())
      .join('\n');

  test('AppColors declares 43 colors and 2 shadow lists', () {
    expect(appColorsNames, hasLength(45));
  });

  test('every AppColors field appears on a foundations page', () {
    final missing = appColorsNames
        .where(
          (name) => !RegExp('\\.$name(?![A-Za-z0-9_\$])').hasMatch(pagesSource),
        )
        .toList();

    expect(missing, isEmpty);
  });

  test('AppTypography declares 13 text styles', () {
    expect(typographyNames, hasLength(13));
  });

  test('every AppTypography text style appears on a foundations page', () {
    final missing = typographyNames
        .where((name) => !_isUsed('AppTypography', name, pagesSource))
        .toList();

    expect(missing, isEmpty);
  });

  test('AppSpacing declares 8 constants', () {
    expect(spacingNames, hasLength(8));
  });

  test('every AppSpacing constant appears on a foundations page', () {
    final missing = spacingNames
        .where((name) => !_isUsed('AppSpacing', name, pagesSource))
        .toList();

    expect(missing, isEmpty);
  });

  test('AppRadius declares 12 constants', () {
    expect(radiusNames, hasLength(12));
  });

  test('every AppRadius constant appears on a foundations page', () {
    final missing = radiusNames
        .where((name) => !_isUsed('AppRadius', name, pagesSource))
        .toList();

    expect(missing, isEmpty);
  });
}
