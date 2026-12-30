import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

const _paddedIconTileHeight = 64.0;

enum CardGroupVariant {
  standard(radius: AppRadius.large),
  feature(radius: AppRadius.extraLarge);

  const CardGroupVariant({required this.radius});

  final double radius;
}

class CardGroup extends StatelessWidget {
  const CardGroup({
    required this.children,
    this.variant = CardGroupVariant.standard,
    super.key,
  });

  final List<Widget> children;
  final CardGroupVariant variant;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(variant.radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: colors.cardShadow,
      ),
      child: Material(
        color: colors.surface,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: ListTileTheme.merge(
          minVerticalPadding: AppSpacing.space12,
          minTileHeight: _paddedIconTileHeight,
          titleAlignment: ListTileTitleAlignment.top,
          child: Column(
            children: [
              for (final (index, child) in children.indexed) ...[
                if (index > 0)
                  const Divider(
                    indent: AppSpacing.space16,
                    endIndent: AppSpacing.space16,
                  ),
                // A ListTile with a subtitle ignores minTileHeight in its layout.
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: _paddedIconTileHeight,
                  ),
                  child: child,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
