import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../motion/reveal_animation.dart';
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
    with SingleTickerProviderStateMixin, RevealAnimation {
  @override
  bool isShown(StickySection widget) => widget.isVisible;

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
                animation: revealAnimation,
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
          animation: revealAnimation,
          child: const SizedBox(height: AppSpacing.space12),
        ),
      ),
    ],
  );
}
