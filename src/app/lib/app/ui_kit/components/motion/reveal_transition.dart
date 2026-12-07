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
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: animation,
    axis: axis.axis,
    alignment: AlignmentDirectional.topStart,
    child: FadeTransition(opacity: animation, child: child),
  );
}
