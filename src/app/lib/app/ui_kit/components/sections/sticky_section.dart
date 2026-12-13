import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../motion/reveal_transition.dart';

class StickySection extends StatefulWidget {
  const StickySection({
    required this.header,
    required this.body,
    this.isVisible = true,
    super.key,
  });

  final Widget header;
  final Widget body;
  final bool isVisible;

  @override
  State<StickySection> createState() => _StickySectionState();
}

class _StickySectionState extends State<StickySection>
    with SingleTickerProviderStateMixin {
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
  void didUpdateWidget(StickySection oldWidget) {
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
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      PinnedHeaderSliver(
        child: ColoredBox(
          color: context.colors.background,
          child: ExcludeSemantics(
            excluding: !widget.isVisible,
            child: IgnorePointer(
              ignoring: !widget.isVisible,
              child: RevealTransition(
                animation: _animation,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.screenMargin,
                    end: AppSpacing.screenMargin,
                    bottom: AppSpacing.space4,
                  ),
                  child: widget.header,
                ),
              ),
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppSpacing.screenMargin,
        ),
        sliver: widget.body,
      ),
      SliverToBoxAdapter(
        child: RevealTransition(
          animation: _animation,
          child: const SizedBox(height: AppSpacing.space12),
        ),
      ),
    ],
  );
}
