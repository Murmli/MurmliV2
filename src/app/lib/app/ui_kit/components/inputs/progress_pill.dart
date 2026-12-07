import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';

const _maxLabelWidth = 80.0;
const _rimWidth = 2.5;
const _processingContentWidth = 20.0;
const _processingArcFraction = 0.25;
const _turnPeriod = Duration(milliseconds: 1200);

class ProgressPill extends StatefulWidget {
  const ProgressPill({
    required this.checkedCount,
    required this.totalCount,
    required this.semanticsLabel,
    this.isProcessing = false,
    super.key,
  });

  final int checkedCount;
  final int totalCount;
  final String semanticsLabel;
  final bool isProcessing;

  @override
  State<ProgressPill> createState() => _ProgressPillState();
}

class _ProgressPillState extends State<ProgressPill>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: _turnPeriod);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTurn();
  }

  @override
  void didUpdateWidget(ProgressPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTurn();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _syncTurn() {
    final shouldTurn =
        widget.isProcessing && !MediaQuery.disableAnimationsOf(context);
    if (!shouldTurn) {
      _turn
        ..stop()
        ..value = 0;
    } else if (!_turn.isAnimating) {
      unawaited(_turn.repeat());
    }
  }

  double get _fillFraction => widget.totalCount <= 0
      ? 0
      : (widget.checkedCount / widget.totalCount).clamp(0, 1);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextTheme.of(context).labelLarge
        ?.copyWith(color: colors.inkSecondary);
    return Semantics(
      label: widget.semanticsLabel,
      excludeSemantics: true,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _fillFraction),
          duration: AppMotion.short(context),
          curve: AppMotion.curve,
          builder: (context, fill, child) => CustomPaint(
            foregroundPainter: _RimPainter(
              fill: fill,
              isProcessing: widget.isProcessing,
              turn: _turn,
              trackColor: colors.line,
              fillColor: colors.onTarget,
              arcColor: colors.inkTertiary,
            ),
            child: child,
          ),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.surfaceSecondary,
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.space8,
                vertical: 2,
              ),
              child: widget.isProcessing
                  ? SizedBox(
                      width: _processingContentWidth,
                      child: Text('', style: style),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _maxLabelWidth,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(_label(context, style), style: style),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  String _label(BuildContext context, TextStyle? style) {
    final spacedLabel = '${widget.checkedCount} / ${widget.totalCount}';
    final painter = TextPainter(
      text: TextSpan(text: spacedLabel, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final fits = painter.width <= _maxLabelWidth;
    painter.dispose();
    return fits ? spacedLabel : '${widget.checkedCount}/${widget.totalCount}';
  }
}

class _RimPainter extends CustomPainter {
  _RimPainter({
    required this.fill,
    required this.isProcessing,
    required this.turn,
    required this.trackColor,
    required this.fillColor,
    required this.arcColor,
  }) : super(repaint: turn);

  final double fill;
  final bool isProcessing;
  final Animation<double> turn;
  final Color trackColor;
  final Color fillColor;
  final Color arcColor;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = _stadiumFromTopCenter(
      (Offset.zero & size).deflate(_rimWidth / 2),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _rimWidth
      ..color = trackColor;
    canvas.drawPath(outline, paint);
    final metric = outline.computeMetrics().single;
    paint
      ..strokeCap = StrokeCap.round
      ..color = isProcessing ? arcColor : fillColor;
    if (isProcessing) {
      final start = metric.length * turn.value;
      final end = start + metric.length * _processingArcFraction;
      canvas.drawPath(
        metric.extractPath(start, math.min(end, metric.length)),
        paint,
      );
      if (end > metric.length) {
        canvas.drawPath(metric.extractPath(0, end - metric.length), paint);
      }
    } else if (fill > 0) {
      canvas.drawPath(metric.extractPath(0, fill * metric.length), paint);
    }
  }

  Path _stadiumFromTopCenter(Rect bounds) {
    final radius = Radius.circular(bounds.shortestSide / 2);
    return Path()
      ..moveTo(bounds.center.dx, bounds.top)
      ..lineTo(bounds.right - radius.x, bounds.top)
      ..arcToPoint(
        Offset(bounds.right - radius.x, bounds.bottom),
        radius: radius,
      )
      ..lineTo(bounds.left + radius.x, bounds.bottom)
      ..arcToPoint(Offset(bounds.left + radius.x, bounds.top), radius: radius)
      ..close();
  }

  @override
  bool shouldRepaint(_RimPainter oldDelegate) =>
      fill != oldDelegate.fill ||
      isProcessing != oldDelegate.isProcessing ||
      trackColor != oldDelegate.trackColor ||
      fillColor != oldDelegate.fillColor ||
      arcColor != oldDelegate.arcColor;
}
