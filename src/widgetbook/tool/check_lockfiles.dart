import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

const regenerationHint =
    'Regenerate the widgetbook lockfile: '
    'cp ../app/pubspec.lock pubspec.lock && fvm flutter pub get';

Map<String, String> readVersions(String path) {
  final packages =
      (loadYaml(File(path).readAsStringSync()) as YamlMap)['packages']
          as YamlMap;
  return {
    for (final entry in packages.entries)
      entry.key as String: (entry.value as YamlMap)['version'] as String,
  };
}

List<String> findMismatches(
  Map<String, String> app,
  Map<String, String> widgetbook,
) => [
  for (final name in widgetbook.keys)
    if (app.containsKey(name) && app[name] != widgetbook[name])
      '$name: ${app[name]} in app, ${widgetbook[name]} in widgetbook',
];

String? findFlutterVersionMismatch(String appFvmrc, String widgetbookFvmrc) {
  final appVersion = _flutterVersion(appFvmrc);
  final widgetbookVersion = _flutterVersion(widgetbookFvmrc);
  if (appVersion == widgetbookVersion) {
    return null;
  }
  return 'Flutter version: $appVersion in app, $widgetbookVersion in widgetbook';
}

String? _flutterVersion(String fvmrc) =>
    (jsonDecode(fvmrc) as Map<String, dynamic>)['flutter'] as String?;

void main() {
  final lines = [
    ...findMismatches(
      readVersions('../app/pubspec.lock'),
      readVersions('pubspec.lock'),
    ),
    ?findFlutterVersionMismatch(
      File('../app/.fvmrc').readAsStringSync(),
      File('.fvmrc').readAsStringSync(),
    ),
  ];
  if (lines.isEmpty) {
    return;
  }
  stderr
    ..writeln(lines.join('\n'))
    ..writeln(regenerationHint);
  exit(1);
}
