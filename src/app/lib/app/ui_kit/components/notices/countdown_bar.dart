import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';

const _height = 3.0;
const _opacity = 0.6;

/// Shrinks from full width to nothing over [duration], after staying full for
/// [delay]. Meant for the dark surface of a snack bar; shows nothing when
/// animations are disabled.
class CountdownBar extends StatefulWidget {
  const CountdownBar({
    required this.duration,
    this.delay = Duration.zero,
    super.key,
  });

  final Duration duration;
  final Duration delay;

  @override
  State<CountdownBar> createState() => _CountdownBarState();
}

class _CountdownBarState extends State<CountdownBar>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.delay + widget.duration,
  );
  late final _remaining = Tween<double>(begin: 1, end: 0).animate(
    CurvedAnimation(parent: _controller, curve: Interval(_delayFraction, 1)),
  );

  double get _delayFraction {
    final total = widget.delay + widget.duration;
    return total == Duration.zero
        ? 0
        : widget.delay.inMicroseconds / total.inMicroseconds;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating && !_controller.isCompleted) {
      unawaited(_controller.forward());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }
    final color = context.colors.background.withValues(alpha: _opacity);
    return SizedBox(
      height: _height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _remaining,
        builder: (context, _) => FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: _remaining.value,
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
