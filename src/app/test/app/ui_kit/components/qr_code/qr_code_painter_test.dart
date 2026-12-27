import 'dart:ui' as ui;

import 'package:app/app/ui_kit/components/qr_code/qr_code_matrix.dart';
import 'package:app/app/ui_kit/components/qr_code/qr_code_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const moduleSize = 10;
  const quietZone = 4;

  testWidgets('paints dark modules on light, inside a quiet zone of four '
      'modules', (tester) async {
    final recorder = ui.PictureRecorder();
    QrCodePainter(
      QrCodeMatrix(moduleCount: 2, isDark: (row, column) => row == column),
    ).paint(Canvas(recorder), const Size.square(10.0 * moduleSize));
    final pixels = (await tester.runAsync(() async {
      final image = await recorder.endRecording().toImage(100, 100);
      return image.toByteData();
    }))!;

    bool isDarkModule(int row, int column) {
      const middle = moduleSize ~/ 2;
      final pixel =
          ((row * moduleSize + middle) * 10 * moduleSize +
              column * moduleSize +
              middle) *
          4;
      return pixels.getUint8(pixel) < 128;
    }

    expect(
      {
        for (var row = 0; row < 10; row++)
          for (var column = 0; column < 10; column++)
            if (isDarkModule(row, column))
              (row - quietZone, column - quietZone),
      },
      {(0, 0), (1, 1)},
    );
  });
}
