import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import 'render_scroll_away_header.dart';

/// A sliver for the start of a vertical scroll view that scrolls away with the
/// content while the list scrolls toward its end.
///
/// While it is fully hidden, the distance scrolled back toward the top adds up
/// across drags. Once that distance reaches the header's own height it comes
/// back; any scroll toward the end resets the count. A partly visible header
/// snaps in after a scroll toward the top and out after a scroll toward the
/// end, a fully hidden one never snaps, and near the top of the list it is
/// plain content. It overlays the content and paints its child on a [Material]
/// in the background color, which the ink of a tappable child needs.
class ScrollAwayHeader extends StatefulWidget {
  const ScrollAwayHeader({required this.child, super.key});

  final Widget child;

  @override
  State<ScrollAwayHeader> createState() => _ScrollAwayHeaderState();
}

class _ScrollAwayHeaderState extends State<ScrollAwayHeader>
    with SingleTickerProviderStateMixin {
  @override
  Widget build(BuildContext context) => _ScrollAwayHeaderSliver(
    vsync: this,
    snapDuration: AppMotion.medium(context),
    child: _SnapTrigger(
      child: Material(color: context.colors.background, child: widget.child),
    ),
  );
}

class _ScrollAwayHeaderSliver extends SingleChildRenderObjectWidget {
  const _ScrollAwayHeaderSliver({
    required this.vsync,
    required this.snapDuration,
    required super.child,
  });

  final TickerProvider vsync;
  final Duration snapDuration;

  @override
  RenderScrollAwayHeader createRenderObject(BuildContext context) =>
      RenderScrollAwayHeader(vsync: vsync, snapDuration: snapDuration);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderScrollAwayHeader renderObject,
  ) {
    renderObject
      ..vsync = vsync
      ..snapDuration = snapDuration;
  }
}

class _SnapTrigger extends StatefulWidget {
  const _SnapTrigger({required this.child});

  final Widget child;

  @override
  State<_SnapTrigger> createState() => _SnapTriggerState();
}

class _SnapTriggerState extends State<_SnapTrigger> {
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.isScrollingNotifier.removeListener(_updateSnap);
    _position = Scrollable.maybeOf(context)?.position
      ?..isScrollingNotifier.addListener(_updateSnap);
  }

  @override
  void dispose() {
    _position?.isScrollingNotifier.removeListener(_updateSnap);
    super.dispose();
  }

  void _updateSnap() {
    context
        .findAncestorRenderObjectOfType<RenderScrollAwayHeader>()
        ?.updateSnap(_position!);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
