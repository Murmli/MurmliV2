import 'package:material_ui/material_ui.dart';

import '../foundations/app_colors.dart';
import '../foundations/app_spacing.dart';
import '../foundations/app_typography.dart';

const double _iconSize = 14;

/// Needs a [Material] ancestor for the ink response with [onTap].
class TextBadge extends StatelessWidget {
  const TextBadge({required this.label, this.icon, this.onTap, super.key});

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final icon = this.icon;
    final onTap = this.onTap;
    final text = Text(
      label,
      style: AppTypography.smallLabel.copyWith(
        fontWeight: FontWeight.w700,
        color: colors.inkSecondary,
      ),
    );
    final badge = DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.surfaceSecondary,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppSpacing.space8,
          vertical: AppSpacing.space4,
        ),
        child: icon == null
            ? text
            : Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.space4,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: _iconSize,
                      color: colors.inkSecondary,
                    ),
                  ),
                  Flexible(child: text),
                ],
              ),
      ),
    );
    if (onTap == null) {
      return badge;
    }
    return Semantics(
      container: true,
      label: label,
      button: true,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: kMinInteractiveDimension,
            minHeight: kMinInteractiveDimension,
          ),
          child: Center(widthFactor: 1, heightFactor: 1, child: badge),
        ),
      ),
    );
  }
}
