import 'dart:io';

import 'package:image/image.dart';

import 'src/web_icons.dart';

void main() {
  final icons = renderWebIcons(readPng(appIconPath));
  for (final entry in icons.entries) {
    File(entry.key).writeAsBytesSync(encodePng(entry.value));
  }
}
