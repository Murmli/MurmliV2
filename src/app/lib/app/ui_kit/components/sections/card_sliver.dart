import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

enum CardSliverVariant { elevated, tinted }

const _startInset = 6.0;

class CardSliver extends StatelessWidget {
  const CardSliver({required this.variant, required this.sliver, super.key});

  final CardSliverVariant variant;
  final Widget sliver;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (color, shadow) = switch (variant) {
      CardSliverVariant.elevated => (colors.surface, colors.cardShadow),
      CardSliverVariant.tinted => (colors.surfaceSecondary, null),
    };
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.listGroup),
        boxShadow: shadow,
      ),
      sliver: SliverPadding(
        padding: const EdgeInsetsDirectional.only(
          start: _startInset,
          end: AppSpacing.space16,
        ),
        sliver: sliver,
      ),
    );
  }
}
