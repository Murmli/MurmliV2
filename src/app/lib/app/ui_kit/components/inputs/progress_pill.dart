import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';

const _maxLabelWidth = 80.0;
const _rimWidth = 2.5;
const _processingContentWidth = 20.0;
const _symbolSize = 12.0;
const _leadingWidth = _symbolSize + AppSpacing.space4;
const _spinnerStrokeWidth = 2.0;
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
    if (!widget.isProcessing || MediaQuery.disableAnimationsOf(context)) {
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
    final duration = AppMotion.short(context);
    final isComplete =
        !widget.isProcessing &&
        widget.totalCount > 0 &&
        widget.checkedCount == widget.totalCount;
    final style = TextTheme.of(context).labelLarge
        ?.copyWith(color: isComplete ? colors.surface : colors.inkSecondary);
    final leading = widget.isProcessing
        ? RotationTransition(
            turns: _turn,
            child: SizedBox.square(
              dimension: _symbolSize,
              child: CustomPaint(painter: _ArcPainter(colors.primary)),
            ),
          )
        : isComplete
        ? Icon(Symbols.check_rounded, size: _symbolSize, color: colors.surface)
        : null;
    final content = widget.isProcessing && widget.totalCount <= 0
        ? Stack(
            alignment: Alignment.center,
            children: [
              const SizedBox(width: _processingContentWidth, child: Text('')),
              ?leading,
            ],
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxLabelWidth),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.space4,
                children: [
                  ?leading,
                  Text(
                    _label(context, style, leading == null ? 0 : _leadingWidth),
                  ),
                ],
              ),
            ),
          );
    return Semantics(
      label: widget.semanticsLabel,
      excludeSemantics: true,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _fillFraction),
          duration: duration,
          curve: AppMotion.curve,
          builder: (context, fill, child) => CustomPaint(
            foregroundPainter: _RimPainter(
              fill: fill,
              trackColor: colors.line,
              fillColor: colors.onTarget,
            ),
            child: child,
          ),
          child: AnimatedContainer(
            duration: duration,
            curve: AppMotion.curve,
            decoration: ShapeDecoration(
              color: isComplete ? colors.onTarget : colors.surfaceSecondary,
              shape: const StadiumBorder(),
            ),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpacing.space8,
              vertical: 2,
            ),
            child: AnimatedDefaultTextStyle(
              duration: duration,
              curve: AppMotion.curve,
              style: style ?? DefaultTextStyle.of(context).style,
              // AnimatedSize asserts in layout when its duration is zero.
              child: duration == Duration.zero
                  ? content
                  : AnimatedSize(
                      duration: duration,
                      curve: AppMotion.curve,
                      child: content,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  String _label(BuildContext context, TextStyle? style, double inset) {
    final spacedLabel = '${widget.checkedCount} / ${widget.totalCount}';
    final painter = TextPainter(
      text: TextSpan(text: spacedLabel, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final fits = painter.width + inset <= _maxLabelWidth;
    painter.dispose();
    return fits ? spacedLabel : '${widget.checkedCount}/${widget.totalCount}';
  }
}

class _RimPainter extends CustomPainter {
  _RimPainter({
    required this.fill,
    required this.trackColor,
    required this.fillColor,
  });

  final double fill;
  final Color trackColor;
  final Color fillColor;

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
    if (fill > 0) {
      final metric = outline.computeMetrics().single;
      paint
        ..strokeCap = StrokeCap.round
        ..color = fillColor;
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
      trackColor != oldDelegate.trackColor ||
      fillColor != oldDelegate.fillColor;
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawArc(
    (Offset.zero & size).deflate(_spinnerStrokeWidth / 2),
    -math.pi / 2,
    1.5 * math.pi,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _spinnerStrokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color,
  );

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => color != oldDelegate.color;
}
