import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_haptics.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';

const _thumbSize = 48.0;
const _thumbInset = AppSpacing.space4;

class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({
    required this.label,
    required this.onConfirmed,
    super.key,
  });

  final String label;
  final VoidCallback onConfirmed;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(vsync: this);
  var _isConfirmed = false;

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_isConfirmed) {
      return;
    }
    _isConfirmed = true;
    _progress.value = 1;
    unawaited(AppHaptics.threshold());
    widget.onConfirmed();
  }

  void _drag(DragUpdateDetails details) {
    if (_isConfirmed) {
      return;
    }
    final travel = context.size!.width - _thumbSize - 2 * _thumbInset;
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    _progress.value += direction * details.primaryDelta! / travel;
    if (_progress.value >= 1) {
      _confirm();
    }
  }

  void _release() {
    if (_isConfirmed) {
      return;
    }
    unawaited(
      _progress.animateTo(
        0,
        duration: AppMotion.short(context),
        curve: AppMotion.curve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return Semantics(
      button: true,
      label: widget.label,
      onTap: _confirm,
      excludeSemantics: true,
      child: GestureDetector(
        onHorizontalDragUpdate: _drag,
        onHorizontalDragEnd: (_) => _release(),
        onHorizontalDragCancel: _release,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: colorScheme.errorContainer,
            shape: const StadiumBorder(),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _TrailPainter(
                    progress: _progress,
                    colorScheme: colorScheme,
                    textDirection: Directionality.of(context),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.all(_thumbInset),
                child: Stack(
                  alignment: AlignmentDirectional.center,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: _thumbSize,
                      ),
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextTheme.of(context).labelLarge
                            ?.copyWith(color: colorScheme.onErrorContainer),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _progress,
                      builder: (context, child) => Align(
                        alignment: AlignmentDirectional(
                          2 * _progress.value - 1,
                          0,
                        ),
                        heightFactor: 1,
                        child: child,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colorScheme.error,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox.square(
                          dimension: _thumbSize,
                          child: Icon(
                            Symbols.arrow_forward_rounded,
                            color: colorScheme.onError,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrailPainter extends CustomPainter {
  _TrailPainter({
    required this.progress,
    required this.colorScheme,
    required this.textDirection,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final ColorScheme colorScheme;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    const leadingLength = _thumbSize + 2 * _thumbInset;
    final width = leadingLength + progress.value * (size.width - leadingLength);
    final left = textDirection == TextDirection.rtl ? size.width - width : 0.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, 0, width, size.height),
        Radius.circular(size.height / 2),
      ),
      Paint()..color = colorScheme.error.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(_TrailPainter oldDelegate) =>
      colorScheme != oldDelegate.colorScheme ||
      textDirection != oldDelegate.textDirection ||
      progress != oldDelegate.progress;
}
