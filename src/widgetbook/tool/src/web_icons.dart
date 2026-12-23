import 'dart:io';

import 'package:image/image.dart';

const String appIconPath =
    '../app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-1024.png';

Image readPng(String path) {
  final image = decodePng(File(path).readAsBytesSync());
  if (image == null) {
    throw FormatException('Not a readable PNG', path);
  }
  return image;
}

Map<String, Image> renderWebIcons(Image appIcon) => {
  'web/favicon.png': _resize(appIcon, 32),
  'web/icons/Icon-192.png': _resize(appIcon, 192),
  'web/icons/Icon-512.png': _resize(appIcon, 512),
  'web/icons/Icon-maskable-192.png': _renderMaskable(appIcon, 192),
  'web/icons/Icon-maskable-512.png': _renderMaskable(appIcon, 512),
};

Image _resize(Image image, int size) => copyResize(
  image,
  width: size,
  height: size,
  interpolation: Interpolation.average,
);

Image _renderMaskable(Image appIcon, int size) {
  // Maskable safe zone: radius of 40 % of the edge, the artwork reaches 44 %.
  final padding = (size * 0.05).ceil();
  return copyExpandCanvas(
    _resize(appIcon, size - 2 * padding),
    padding: padding,
    backgroundColor: ColorRgb8(0xf5, 0x7f, 0x17),
  );
}
