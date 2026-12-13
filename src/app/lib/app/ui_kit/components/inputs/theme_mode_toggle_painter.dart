import 'package:material_ui/material_ui.dart';

import '../../foundations/app_sky_colors.dart';

const _thumbInset = 6.0;
const _cloudSinkDistance = 40.0;
const _starRadius = 1.5;
const _shadowBlur = 4.0;

const _clouds = [
  (start: 0.56, top: 14.0, width: 46.0, height: 14.0),
  (start: 0.74, top: 30.0, width: 34.0, height: 12.0),
  (start: 0.62, top: 42.0, width: 28.0, height: 10.0),
];

const _stars = [
  Offset(0.10, 0.25),
  Offset(0.17, 0.62),
  Offset(0.25, 0.34),
  Offset(0.33, 0.70),
  Offset(0.40, 0.22),
  Offset(0.46, 0.52),
];

const _craters = [
  (offset: Offset(8, -8), radius: 6.0),
  (offset: Offset(-9, 5), radius: 4.0),
  (offset: Offset(5, 11), radius: 3.5),
];

class ThemeModeTogglePainter extends CustomPainter {
  const ThemeModeTogglePainter({
    required this.position,
    required this.textDirection,
  });

  final double position;
  final TextDirection textDirection;

  double get _towardSystem => (position * 2).clamp(0, 1);

  double get _towardDark => (position * 2 - 1).clamp(0, 1);

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final pill = RRect.fromRectAndRadius(
      bounds,
      Radius.circular(size.height / 2),
    );
    canvas
      ..save()
      ..clipRRect(pill);
    if (textDirection == TextDirection.rtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    _paintSky(canvas, bounds);
    _paintStars(canvas, size);
    _paintClouds(canvas, size);
    _paintInnerShadow(canvas, pill);
    _paintThumb(canvas, size);
    canvas.restore();
  }

  void _paintSky(Canvas canvas, Rect bounds) {
    const lightSky = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [AppSkyColors.lightSkyTop, AppSkyColors.lightSkyBottom],
    );
    const systemSky = LinearGradient(
      colors: [
        AppSkyColors.systemSkyStart,
        AppSkyColors.systemSkyMiddle,
        AppSkyColors.systemSkyEnd,
      ],
    );
    const darkSky = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [AppSkyColors.darkSkyTop, AppSkyColors.darkSkyBottom],
    );
    final (base, overlay, overlayOpacity) = position <= 0.5
        ? (lightSky, systemSky, _towardSystem)
        : (systemSky, darkSky, _towardDark);
    canvas.drawRect(bounds, Paint()..shader = base.createShader(bounds));
    if (overlayOpacity > 0) {
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = overlay.withOpacity(overlayOpacity).createShader(bounds),
      );
    }
  }

  void _paintStars(Canvas canvas, Size size) {
    final opacity = 0.35 * _towardSystem + 0.65 * _towardDark;
    if (opacity <= 0) {
      return;
    }
    final paint = Paint()..color = AppSkyColors.star.withValues(alpha: opacity);
    for (final star in _stars) {
      canvas.drawCircle(
        Offset(star.dx * size.width, star.dy * size.height),
        _starRadius,
        paint,
      );
    }
  }

  void _paintClouds(Canvas canvas, Size size) {
    final opacity = (0.95 - 0.4 * _towardSystem) * (1 - _towardDark);
    if (opacity <= 0) {
      return;
    }
    final paint = Paint()
      ..color = AppSkyColors.cloud.withValues(alpha: opacity);
    final sink = _cloudSinkDistance * _towardDark;
    for (final cloud in _clouds) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            cloud.start * size.width,
            cloud.top + sink,
            cloud.width,
            cloud.height,
          ),
          Radius.circular(cloud.height / 2),
        ),
        paint,
      );
    }
  }

  void _paintInnerShadow(Canvas canvas, RRect pill) {
    final shadow = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(pill.outerRect.inflate(_shadowBlur * 4))
      ..addRRect(pill.shift(const Offset(0, 2)));
    canvas.drawPath(
      shadow,
      Paint()
        ..color = AppSkyColors.innerShadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _shadowBlur),
    );
  }

  void _paintThumb(Canvas canvas, Size size) {
    final radius = size.height / 2 - _thumbInset;
    final start = _thumbInset + radius;
    final center = Offset(
      start + (size.width - 2 * start) * position,
      size.height / 2,
    );
    canvas.drawCircle(
      center.translate(0, 2),
      radius,
      Paint()
        ..color = AppSkyColors.thumbShadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _shadowBlur),
    );
    canvas.drawCircle(center, radius, Paint()..color = AppSkyColors.moon);
    if (_towardDark > 0) {
      final craterPaint = Paint()
        ..color = AppSkyColors.crater.withValues(
          alpha: AppSkyColors.crater.a * _towardDark,
        );
      for (final crater in _craters) {
        canvas.drawCircle(center + crater.offset, crater.radius, craterPaint);
      }
    }
    final thumb = Rect.fromCircle(center: center, radius: radius);
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTWH(
          thumb.left,
          thumb.top,
          thumb.width * (1 - position),
          thumb.height,
        ),
      )
      ..drawCircle(center, radius, Paint()..color = AppSkyColors.sun)
      ..restore();
  }

  @override
  bool shouldRepaint(ThemeModeTogglePainter oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.textDirection != textDirection;
}
