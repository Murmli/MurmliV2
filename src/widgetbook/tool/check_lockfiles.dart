import 'dart:io';

import 'src/lockfiles.dart';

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
