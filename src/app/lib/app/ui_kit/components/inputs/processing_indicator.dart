import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';

const _diameter = 20.0;
const _strokeWidth = 2.5;
const _turnPeriod = Duration(milliseconds: 1200);

class ProcessingIndicator extends HookWidget {
  const ProcessingIndicator({required this.semanticsLabel, super.key});

  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final turn = useAnimationController(duration: _turnPeriod);
    final isStill = MediaQuery.disableAnimationsOf(context);
    useEffect(() {
      if (isStill) {
        turn.reset();
      } else {
        unawaited(turn.repeat());
      }
      return null;
    }, [isStill]);
    return Semantics(
      label: semanticsLabel,
      child: RotationTransition(
        turns: turn,
        child: CustomPaint(
          size: const Size.square(_diameter),
          painter: _ArcPainter(context.colors.primary),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawArc(
    (Offset.zero & size).deflate(_strokeWidth / 2),
    -math.pi / 2,
    1.5 * math.pi,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color,
  );

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => color != oldDelegate.color;
}
