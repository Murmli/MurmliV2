import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

const _darkTintShare = 0.6;

enum CardSliverVariant { elevated, tinted }

/// [flush] suits rows whose tap targets reach the card's edges, they bring
/// their own insets.
enum CardSliverInset {
  standard(start: 6, end: AppSpacing.space16),
  flush(start: 0, end: 0);

  const CardSliverInset({required this.start, required this.end});

  final double start;
  final double end;
}

class CardSliver extends StatelessWidget {
  const CardSliver({
    required this.variant,
    required this.sliver,
    this.inset = CardSliverInset.standard,
    super.key,
  });

  final CardSliverVariant variant;
  final CardSliverInset inset;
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
    final borderRadius = BorderRadius.circular(AppRadius.large);
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius,
        boxShadow: shadow,
      ),
      sliver: SliverClipRRect(
        borderRadius: borderRadius,
        // The pinned header covers the rows itself; any other behavior would
        // round the clip at the header's edge instead of the card's corners.
        clipOverlap: ClipOverlapBehavior.none,
        sliver: SliverPadding(
          padding: EdgeInsetsDirectional.only(
            start: inset.start,
            end: inset.end,
          ),
          sliver: sliver,
        ),
      ),
    );
  }
}
