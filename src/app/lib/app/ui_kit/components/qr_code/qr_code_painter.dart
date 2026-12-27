import 'package:material_ui/material_ui.dart';

import 'qr_code_matrix.dart';

/// The light border, in modules, that scanners need around a QR code.
const _quietZone = 4;

/// Dark on light in both designs, because many scanners cannot read an
/// inverted code.
class QrCodePainter extends CustomPainter {
  const QrCodePainter(this.matrix);

  final QrCodeMatrix matrix;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final moduleSize =
        size.shortestSide / (matrix.moduleCount + 2 * _quietZone);
    final darkModules = Path();
    for (var row = 0; row < matrix.moduleCount; row++) {
      for (var column = 0; column < matrix.moduleCount; column++) {
        if (matrix.isDark(row, column)) {
          darkModules.addRect(
            Rect.fromLTWH(
              (column + _quietZone) * moduleSize,
              (row + _quietZone) * moduleSize,
              moduleSize,
              moduleSize,
            ),
          );
        }
      }
    }
    // Antialiasing would leave light lines between neighboring modules.
    canvas.drawPath(
      darkModules,
      Paint()
        ..color = Colors.black
        ..isAntiAlias = false,
    );
  }

  @override
  bool shouldRepaint(QrCodePainter oldDelegate) => oldDelegate.matrix != matrix;
}
