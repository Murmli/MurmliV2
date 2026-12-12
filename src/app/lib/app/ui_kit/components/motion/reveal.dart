import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_motion.dart';
import 'reveal_transition.dart';

class Reveal extends StatefulWidget {
  const Reveal({
    required this.isVisible,
    required this.child,
    this.axis = RevealAxis.vertical,
    super.key,
  });

  final bool isVisible;
  final RevealAxis axis;
  final Widget child;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    value: widget.isVisible ? 1 : 0,
  );
  late final _animation = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.curve,
    reverseCurve: AppMotion.reverseCurve,
  );

  @override
  void didUpdateWidget(Reveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible == widget.isVisible) {
      return;
    }
    final duration = AppMotion.medium(context);
    _controller
      ..duration = duration
      ..reverseDuration = duration;
    unawaited(widget.isVisible ? _controller.forward() : _controller.reverse());
  }

  @override
  void dispose() {
    _animation.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !widget.isVisible,
    child: IgnorePointer(
      ignoring: !widget.isVisible,
      child: RevealTransition(
        animation: _animation,
        axis: widget.axis,
        child: widget.child,
      ),
    ),
  );
}
