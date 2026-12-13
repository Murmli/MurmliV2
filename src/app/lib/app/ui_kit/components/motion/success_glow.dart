import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';

const _glowBlurRadius = 16.0;
const _glowSpreadRadius = 2.0;
const _glowOpacity = 0.6;

/// Glows once around a pill-shaped [child] each time [isActive] turns true;
/// under reduced motion it never glows.
class SuccessGlow extends StatefulWidget {
  const SuccessGlow({required this.isActive, required this.child, super.key});

  final bool isActive;
  final Widget child;

  @override
  State<SuccessGlow> createState() => _SuccessGlowState();
}

class _SuccessGlowState extends State<SuccessGlow>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this);

  @override
  void didUpdateWidget(SuccessGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive || !widget.isActive) {
      return;
    }
    final duration = AppMotion.medium(context);
    if (duration == Duration.zero) {
      return;
    }
    _pulse.duration = duration * 2;
    unawaited(_pulse.forward(from: 0));
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.colors.onTarget;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final strength = _pulse.isAnimating
            ? math.sin(math.pi * _pulse.value)
            : 0.0;
        return DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            shadows: strength > 0
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: _glowOpacity * strength),
                      blurRadius: _glowBlurRadius * strength,
                      spreadRadius: _glowSpreadRadius * strength,
                    ),
                  ]
                : null,
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
