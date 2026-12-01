import 'dart:convert';
import 'dart:io';

import 'package:app/app/features/settings/app_language.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the keys of the languages are the languages the server accepts', () {
    final settingsFile = jsonDecode(
      File('../sync-cases/account/settings.json').readAsStringSync(),
    ) as Map<String, Object?>;

    expect([
      for (final language in AppLanguage.values) language.key,
    ], unorderedEquals(settingsFile['languages']! as List<Object?>));
  });
}
