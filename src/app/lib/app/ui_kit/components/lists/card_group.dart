import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

enum CardGroupVariant {
  standard(radius: AppRadius.card),
  feature(radius: AppRadius.featureCard);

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
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            vertical: AppSpacing.space8,
          ),
          child: Column(
            children: [
              for (final (index, child) in children.indexed) ...[
                if (index > 0)
                  const Divider(
                    indent: AppSpacing.space16,
                    endIndent: AppSpacing.space16,
                  ),
                child,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
