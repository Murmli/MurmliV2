import 'dart:io';

import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/app/ui_kit/foundations/app_typography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

typedef _CatalogEntry = ({String shownName, String tokenName});

const _foundationsPath = '../app/lib/app/ui_kit/foundations';
const _catalogPath = 'lib/use_cases/foundations/tokens';

final _constantDeclaration = RegExp(
  r'^\s*static const double (\w+)',
  multiLine: true,
);

String _read(String path) => File(path).readAsStringSync();

String _readCatalog(String relativePath) =>
    _read('$_catalogPath/$relativePath');

String _readCatalogFolder(String relativePath) =>
    Directory('$_catalogPath/$relativePath')
        .listSync()
        .whereType<File>()
        .map((file) => file.readAsStringSync())
        .join('\n');

List<String> _tokenNames(String source, RegExp pattern) =>
    pattern.allMatches(source).map((match) => match.group(1)!).toList();

String _classBody(String source, String className) => RegExp(
  'abstract final class $className \\{(.*?)\\n\\}',
  dotAll: true,
).firstMatch(source)!.group(1)!;

List<_CatalogEntry> _entries(String source, RegExp pattern) => pattern
    .allMatches(source)
    .map((match) => (shownName: match.group(1)!, tokenName: match.group(2)!))
    .toList();

List<_CatalogEntry> _misnamed(List<_CatalogEntry> entries) =>
    entries.where((entry) => entry.shownName != entry.tokenName).toList();

List<String> _withoutOwningEntry(
  List<String> tokenNames,
  List<_CatalogEntry> entries,
) => tokenNames
    .where((name) => !entries.contains((shownName: name, tokenName: name)))
    .toList();

final _colorEntry = RegExp(
  r"ColorEntry\(\s*name: '(\w+)',\s*color: colors\.(\w+),?\s*\)",
);
final _shadowEntry = RegExp(
  r"_ShadowLevel\(\s*name: '(\w+)',\s*shadows: colors\.(\w+),?\s*\)",
);
final _typographyEntry = RegExp(
  r"name: '(\w+)',\s*style: AppTypography\.(\w+),",
);
final _spacingEntry = RegExp(
  r"(?:\(name: '(\w+)', value: AppSpacing\.(\w+)\)|_SpacingRow\(\s*name: '(\w+)',\s*caption: [^,]+,\s*gap: AppSpacing\.(\w+),?\s*\))",
);
final _radiusEntry = RegExp(r"\(name: '(\w+)', value: AppRadius\.(\w+)\)");

List<_CatalogEntry> _spacingEntries(String source) => _spacingEntry
    .allMatches(source)
    .map(
      (match) => (
        shownName: match.group(1) ?? match.group(3)!,
        tokenName: match.group(2) ?? match.group(4)!,
      ),
    )
    .toList();

final _typographyStyles = <String, TextStyle>{
  'display': AppTypography.display,
  'hero': AppTypography.hero,
  'brand': AppTypography.brand,
  'wordmark': AppTypography.wordmark,
  'title': AppTypography.title,
  'dialogTitle': AppTypography.dialogTitle,
  'heading': AppTypography.heading,
  'bodyLarge': AppTypography.bodyLarge,
  'button': AppTypography.button,
  'body': AppTypography.body,
  'label': AppTypography.label,
  'smallLabel': AppTypography.smallLabel,
  'rowTitle': AppTypography.rowTitle,
  'sectionTitle': AppTypography.sectionTitle,
  'rowDetail': AppTypography.rowDetail,
};

final _textThemeRoles = <String, TextStyle? Function(TextTheme)>{
  'displayMedium': (theme) => theme.displayMedium,
  'displaySmall': (theme) => theme.displaySmall,
  'headlineSmall': (theme) => theme.headlineSmall,
  'titleLarge': (theme) => theme.titleLarge,
  'titleMedium': (theme) => theme.titleMedium,
  'titleSmall': (theme) => theme.titleSmall,
  'bodyLarge': (theme) => theme.bodyLarge,
  'bodyMedium': (theme) => theme.bodyMedium,
  'bodySmall': (theme) => theme.bodySmall,
  'labelLarge': (theme) => theme.labelLarge,
  'labelMedium': (theme) => theme.labelMedium,
  'labelSmall': (theme) => theme.labelSmall,
};

final _typographyRow = RegExp(
  r"name: '(\w+)',\s*style: AppTypography\.\w+,\s*roles: \[([^\]]*)\]",
);
final _typographyRole = RegExp(r"'(\w+)(?: \(weight (\d+)\))?'");

void main() {
  final colorsSource = _read('$_foundationsPath/app_colors.dart');
  final spacingSource = _read('$_foundationsPath/app_spacing.dart');
  final colorTokens = _tokenNames(
    colorsSource,
    RegExp(r'^\s*final Color (\w+);', multiLine: true),
  );
  final shadowTokens = _tokenNames(
    colorsSource,
    RegExp(r'^\s*final List<BoxShadow> (\w+);', multiLine: true),
  );
  final typographyTokens = _tokenNames(
    _read('$_foundationsPath/app_typography.dart'),
    RegExp(r'^\s*static const (\w+) = TextStyle\(', multiLine: true),
  );
  final spacingTokens = _tokenNames(
    _classBody(spacingSource, 'AppSpacing'),
    _constantDeclaration,
  );
  final radiusTokens = _tokenNames(
    _classBody(spacingSource, 'AppRadius'),
    _constantDeclaration,
  );
  final colorEntries = _entries(_readCatalogFolder('colors'), _colorEntry);
  final shadowEntries = _entries(_readCatalog('shadows.dart'), _shadowEntry);
  final typographyEntries = _entries(
    _readCatalog('typography.dart'),
    _typographyEntry,
  );
  final spacingEntries = _spacingEntries(_readCatalog('spacing.dart'));
  final radiusEntries = _entries(_readCatalog('radius.dart'), _radiusEntry);

  test('token lists are non-empty and contain the sentinel tokens', () {
    expect(colorTokens, contains('inkSecondary'));
    expect(shadowTokens, contains('cardShadow'));
    expect(typographyTokens, contains('title'));
    expect(spacingTokens, contains('screenMargin'));
    expect(radiusTokens, contains('small'));
  });

  test('an entry that shows another name than its token is reported', () {
    final entries = _entries(
      "ColorEntry(name: 'ink', color: colors.inkSecondary)",
      _colorEntry,
    );

    expect(_misnamed(entries), [(shownName: 'ink', tokenName: 'inkSecondary')]);
  });

  group('every token has an owning catalog entry with its name', () {
    final cases = {
      'AppColors colors': (colorTokens, colorEntries),
      'AppColors shadows': (shadowTokens, shadowEntries),
      'AppTypography': (typographyTokens, typographyEntries),
      'AppSpacing': (spacingTokens, spacingEntries),
      'AppRadius': (radiusTokens, radiusEntries),
    };
    for (final MapEntry(key: title, value: (tokens, entries))
        in cases.entries) {
      test(title, () {
        expect(_withoutOwningEntry(tokens, entries), isEmpty);
        expect(_misnamed(entries), isEmpty);
      });
    }
  });

  test('the typography page lists roles that match the app theme', () {
    final textTheme = AppTheme.light.textTheme;
    final mismatches = <String>[];
    final rows = _typographyRow.allMatches(_readCatalog('typography.dart'));
    expect(rows, isNotEmpty);
    for (final row in rows) {
      final name = row.group(1)!;
      final style = _typographyStyles[name];
      expect(style, isNotNull, reason: 'No style registered for $name');
      for (final role in _typographyRole.allMatches(row.group(2)!)) {
        final roleName = role.group(1)!;
        final roleStyle = _textThemeRoles[roleName]?.call(textTheme);
        expect(roleStyle, isNotNull, reason: 'No role registered: $roleName');
        final annotatedWeight = role.group(2);
        final expectedWeight = annotatedWeight == null
            ? style!.fontWeight
            : FontWeight.values.firstWhere(
                (weight) => weight.value == int.parse(annotatedWeight),
              );
        final matches =
            roleStyle!.fontSize == style!.fontSize &&
            roleStyle.height == style.height &&
            roleStyle.letterSpacing == style.letterSpacing &&
            roleStyle.fontFamily == style.fontFamily &&
            roleStyle.fontWeight == expectedWeight;
        if (!matches) {
          mismatches.add('$name -> $roleName');
        }
      }
    }

    expect(mismatches, isEmpty);
  });
}
