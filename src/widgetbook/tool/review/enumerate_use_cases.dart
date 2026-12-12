import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:murmli_widgetbook/main.directories.g.dart';
import 'package:widgetbook/widgetbook.dart';

void main() {
  test('writes the use case paths of the generated directory tree', () {
    final outputPath = Platform.environment['REVIEW_USE_CASES_FILE'];
    if (outputPath == null) {
      fail('REVIEW_USE_CASES_FILE is not set');
    }
    final useCases = [
      for (final leaf in WidgetbookRoot(
        children: directories,
      ).leaves.whereType<WidgetbookUseCase>())
        {'path': leaf.path, 'name': leaf.name},
    ];
    File(outputPath)
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(useCases));
  });
}
