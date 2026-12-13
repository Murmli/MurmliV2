import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

const _darkTintShare = 0.6;

enum CardSliverVariant { elevated, tinted }

/// Where the rows start inside the card. [flush] suits rows that place a tap
/// target of their own against the card's start edge.
enum CardSliverStartInset {
  standard(6),
  flush(0);

  const CardSliverStartInset(this.extent);

  final double extent;
}

class CardSliver extends StatelessWidget {
  const CardSliver({
    required this.variant,
    required this.sliver,
    this.startInset = CardSliverStartInset.standard,
    super.key,
  });

  final CardSliverVariant variant;
  final CardSliverStartInset startInset;
  final Widget sliver;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (color, shadow) = switch (variant) {
      CardSliverVariant.elevated => (colors.surface, colors.cardShadow),
      CardSliverVariant.tinted => (
        // In dark mode surfaceSecondary is lighter than the cards around it;
        // the tint must sink below them instead.
        Theme.of(context).brightness == Brightness.dark
            ? Color.lerp(colors.background, colors.surface, _darkTintShare)!
            : colors.surfaceSecondary,
        null,
      ),
    };
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.large),
        boxShadow: shadow,
      ),
      sliver: SliverPadding(
        padding: EdgeInsetsDirectional.only(
          start: startInset.extent,
          end: AppSpacing.space16,
        ),
        sliver: sliver,
      ),
    );
  }
}
