import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum RevealAxis {
  vertical(Axis.vertical),
  horizontal(Axis.horizontal);

  const RevealAxis(this.axis);

  final Axis axis;
}

class RevealTransition extends StatelessWidget {
  const RevealTransition({
    required this.animation,
    required this.child,
    this.axis = RevealAxis.vertical,
    super.key,
  });

  final Animation<double> animation;
  final RevealAxis axis;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final factor = math.max(animation.value, 0.0);
      // Clips only while sizing, so a glow around the child stays whole.
      return ClipRect(
        clipBehavior: factor < 1 ? Clip.hardEdge : Clip.none,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          heightFactor: axis == RevealAxis.vertical ? factor : null,
          widthFactor: axis == RevealAxis.horizontal ? factor : null,
          child: child,
        ),
      );
    },
    child: FadeTransition(opacity: animation, child: child),
  );
}
