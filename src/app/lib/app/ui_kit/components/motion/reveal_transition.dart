import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class RevealTransition extends StatelessWidget {
  const RevealTransition({
    required this.animation,
    required this.child,
    super.key,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final factor = math.max(animation.value, 0.0);
      // Clips only while sizing, so a shadow around the child stays whole.
      return ClipRect(
        clipBehavior: factor < 1 ? Clip.hardEdge : Clip.none,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          heightFactor: factor,
          child: child,
        ),
      );
    },
    child: FadeTransition(opacity: animation, child: child),
  );
}
