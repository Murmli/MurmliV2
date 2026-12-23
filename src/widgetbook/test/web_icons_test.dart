import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/src/web_icons.dart';

void main() {
  final icons = renderWebIcons(readPng(appIconPath));

  for (final size in [192, 512]) {
    test(
      'maskable icon of $size pixels keeps the artwork in the safe zone',
      () {
        final center = Point<num>((size - 1) / 2, (size - 1) / 2);
        final distances = [
          for (final pixel in icons['web/icons/Icon-maskable-$size.png']!)
            if (pixel.r != 0xf5 || pixel.g != 0x7f || pixel.b != 0x17)
              center.distanceTo(Point(pixel.x, pixel.y)),
        ];

        expect(distances.reduce(max), lessThanOrEqualTo(0.4 * size));
      },
    );
  }

  test('committed icons match the icon of the app', () {
    final outdated = [
      for (final entry in icons.entries)
        if (!listEquals(readPng(entry.key).getBytes(), entry.value.getBytes()))
          entry.key,
    ];

    expect(
      outdated,
      isEmpty,
      reason: 'Regenerate: fvm dart run tool/generate_web_icons.dart',
    );
  });
}
