import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import 'render_scroll_away_header.dart';

/// A sliver for the start of a vertical scroll view whose [top] and [bottom]
/// scroll away with the content while the list scrolls toward its end, and
/// whose [pinned] part between them stays at the top.
///
/// While both are fully hidden, the distance scrolled back toward the top adds
/// up across drags. Once that distance reaches the height of [top] they come
/// back, [bottom] first; any scroll toward the end resets the count. Partly
/// visible parts snap in together after a scroll toward the top and out
/// together after a scroll toward the end, fully hidden ones never snap, and
/// near the top of the list all three are plain content.
///
/// While [bottom] has the focus only [top] scrolls away, while [top] has it
/// nothing does, and a hidden part that receives the focus slides in. A view
/// without room for all three and a row shows no [top] while [bottom] has the
/// focus, unless the list stands at its start.
///
/// The sliver overlays the content and paints each part on a [Material] in the
/// background color, which the ink of a tappable child needs.
class ScrollAwayHeader extends StatefulWidget {
  const ScrollAwayHeader({
    required this.top,
    required this.pinned,
    required this.bottom,
    super.key,
  });

  final Widget top;
  final Widget pinned;
  final Widget bottom;

  @override
  State<ScrollAwayHeader> createState() => _ScrollAwayHeaderState();
}

class _ScrollAwayHeaderState extends State<ScrollAwayHeader>
    with SingleTickerProviderStateMixin {
  ScrollPosition? _position;
  ScrollAwayHeaderPart? _focusedPart;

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
    (context.findRenderObject() as RenderScrollAwayHeader?)?.updateSnap(
      _position!,
    );
  }

  // The part that loses the focus can report it after the one that gains it.
  void _updateFocus(ScrollAwayHeaderPart part, bool hasFocus) {
    if (hasFocus) {
      setState(() => _focusedPart = part);
    } else if (_focusedPart == part) {
      setState(() => _focusedPart = null);
    }
  }

  @override
  Widget build(BuildContext context) => _ScrollAwayHeaderSliver(
    vsync: this,
    snapDuration: AppMotion.medium(context),
    focusedPart: _focusedPart,
    onFocusChange: _updateFocus,
    header: widget,
  );
}

class _ScrollAwayHeaderSliver
    extends
        SlottedMultiChildRenderObjectWidget<ScrollAwayHeaderPart, RenderBox> {
  const _ScrollAwayHeaderSliver({
    required this.vsync,
    required this.snapDuration,
    required this.focusedPart,
    required this.onFocusChange,
    required this.header,
  });

  final TickerProvider vsync;
  final Duration snapDuration;
  final ScrollAwayHeaderPart? focusedPart;
  final void Function(ScrollAwayHeaderPart part, bool hasFocus) onFocusChange;
  final ScrollAwayHeader header;

  @override
  Iterable<ScrollAwayHeaderPart> get slots => ScrollAwayHeaderPart.values;

  @override
  Widget childForSlot(ScrollAwayHeaderPart slot) => _Part(
    onFocusChange: (hasFocus) => onFocusChange(slot, hasFocus),
    child: switch (slot) {
      ScrollAwayHeaderPart.top => header.top,
      ScrollAwayHeaderPart.pinned => header.pinned,
      ScrollAwayHeaderPart.bottom => header.bottom,
    },
  );

  @override
  RenderScrollAwayHeader createRenderObject(BuildContext context) =>
      RenderScrollAwayHeader(vsync: vsync, snapDuration: snapDuration);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderScrollAwayHeader renderObject,
  ) {
    renderObject
      ..snapDuration = snapDuration
      ..focusedPart = focusedPart;
  }
}

class _Part extends StatelessWidget {
  const _Part({required this.onFocusChange, required this.child});

  final ValueChanged<bool> onFocusChange;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onFocusChange: onFocusChange,
    child: Semantics(
      container: true,
      explicitChildNodes: true,
      child: Material(color: context.colors.background, child: child),
    ),
  );
}
