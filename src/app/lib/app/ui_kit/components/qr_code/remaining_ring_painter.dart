import 'package:material_ui/material_ui.dart';

/// A rounded frame of which [fraction] is drawn in [color], from the middle of
/// the top edge clockwise, the rest in [trackColor].
class RemainingRingPainter extends CustomPainter {
  const RemainingRingPainter({
    required this.fraction,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    required this.cornerRadius,
  });

  final double fraction;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final double cornerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = (Offset.zero & size).deflate(strokeWidth / 2);
    final corner = Radius.circular(cornerRadius - strokeWidth / 2);
    final ring = Path()
      ..moveTo(frame.center.dx, frame.top)
      ..lineTo(frame.right - corner.x, frame.top)
      ..arcToPoint(Offset(frame.right, frame.top + corner.y), radius: corner)
      ..lineTo(frame.right, frame.bottom - corner.y)
      ..arcToPoint(Offset(frame.right - corner.x, frame.bottom), radius: corner)
      ..lineTo(frame.left + corner.x, frame.bottom)
      ..arcToPoint(Offset(frame.left, frame.bottom - corner.y), radius: corner)
      ..lineTo(frame.left, frame.top + corner.y)
      ..arcToPoint(Offset(frame.left + corner.x, frame.top), radius: corner)
      ..close();
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(ring, paint..color = trackColor);
    if (fraction > 0) {
      final metric = ring.computeMetrics().single;
      canvas.drawPath(
        metric.extractPath(0, metric.length * fraction),
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(RemainingRingPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.cornerRadius != cornerRadius;
}
