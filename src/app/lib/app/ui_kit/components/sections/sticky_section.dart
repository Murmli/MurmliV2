import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../motion/reveal.dart';

class StickySection extends StatelessWidget {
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
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      PinnedHeaderSliver(
        child: ColoredBox(
          color: context.colors.background,
          child: ExcludeFocus(
            excluding: !isVisible,
            child: Reveal(
              isVisible: isVisible,
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: AppSpacing.screenMargin,
                ),
                child: header,
              ),
            ),
          ),
        ),
      ),
      // Not part of the header, whose background would cover the edge that a
      // card paints outside of its bounds.
      SliverToBoxAdapter(
        child: Reveal(
          isVisible: isVisible,
          child: const SizedBox(height: AppSpacing.space4),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppSpacing.screenMargin,
        ),
        sliver: body,
      ),
      SliverToBoxAdapter(
        child: Reveal(
          isVisible: isVisible,
          child: const SizedBox(height: AppSpacing.space12),
        ),
      ),
    ],
  );
}
