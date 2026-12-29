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
                padding: const EdgeInsetsDirectional.only(
                  start: AppSpacing.screenMargin,
                  end: AppSpacing.screenMargin,
                  bottom: AppSpacing.space4,
                ),
                child: header,
              ),
            ),
          ),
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
