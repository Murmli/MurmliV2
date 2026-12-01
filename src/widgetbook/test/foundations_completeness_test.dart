import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final tokenFields = RegExp(
    r'^\s*final (?:Color|List<BoxShadow>) (\w+);',
    multiLine: true,
  );
  final appColorsNames = tokenFields
      .allMatches(
        File('../app/lib/app/ui_kit/foundations/app_colors.dart')
            .readAsStringSync(),
      )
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
}
