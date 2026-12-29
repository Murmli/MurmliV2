import 'package:material_ui/material_ui.dart';

import 'reveal_animation.dart';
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

class _RevealState extends State<Reveal>
    with SingleTickerProviderStateMixin, RevealAnimation {
  @override
  bool isShown(Reveal widget) => widget.isVisible;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !widget.isVisible,
    child: IgnorePointer(
      ignoring: !widget.isVisible,
      child: RevealTransition(
        animation: revealAnimation,
        axis: widget.axis,
        child: widget.child,
      ),
    ),
  );
}
