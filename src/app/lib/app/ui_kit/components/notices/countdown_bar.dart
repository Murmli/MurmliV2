import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';

const _height = 3.0;
const _opacity = 0.6;

/// Shrinks from full width to nothing over [duration], after staying full for
/// [delay]. Meant for the dark surface of a snack bar; shows nothing when
/// animations are disabled.
class CountdownBar extends HookWidget {
  const CountdownBar({
    required this.duration,
    this.delay = Duration.zero,
    super.key,
  });

  final Duration duration;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final total = delay + duration;
    final controller = useAnimationController(duration: total);
    final isStill = MediaQuery.disableAnimationsOf(context);
    useEffect(() {
      if (isStill) {
        controller.stop();
      } else if (!controller.isCompleted) {
        unawaited(controller.forward());
      }
      return null;
    }, [isStill]);
    if (isStill) {
      return const SizedBox.shrink();
    }
    final delayFraction = total == Duration.zero
        ? 0.0
        : delay.inMicroseconds / total.inMicroseconds;
    final remaining = controller.drive(
      Tween<double>(
        begin: 1,
        end: 0,
      ).chain(CurveTween(curve: Interval(delayFraction, 1))),
    );
    final color = context.colors.background.withValues(alpha: _opacity);
    return SizedBox(
      height: _height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: remaining,
        builder: (context, _) => FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: remaining.value,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.all(
                Radius.circular(_height / 2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
