import 'package:material_ui/material_ui.dart';

import '../foundations/app_colors.dart';
import '../foundations/app_spacing.dart';

enum RoundIconButtonVariant {
  elevated(diameter: 48, iconSize: AppIconSize.medium),
  plain(diameter: 44, iconSize: AppIconSize.medium),
  plainSmallIcon(diameter: 44, iconSize: AppIconSize.small),
  plainTertiary(diameter: 44, iconSize: AppIconSize.medium),
  tonal(diameter: 44, iconSize: AppIconSize.medium);

  const RoundIconButtonVariant({
    required this.diameter,
    required this.iconSize,
  });

  final double diameter;
  final double iconSize;
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.variant = RoundIconButtonVariant.elevated,
    this.focusNode,
    super.key,
  });

  final IconData icon;
  final String tooltip;

  /// Without it the button is disabled.
  final VoidCallback? onPressed;
  final RoundIconButtonVariant variant;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (enabledFill, enabledShadows, foreground) = switch (variant) {
      RoundIconButtonVariant.elevated => (
        colors.surface,
        colors.cardShadow,
        colors.ink,
      ),
      RoundIconButtonVariant.plain || RoundIconButtonVariant.plainSmallIcon => (
        null,
        null,
        colors.inkSecondary,
      ),
      RoundIconButtonVariant.plainTertiary => (null, null, colors.inkTertiary),
      RoundIconButtonVariant.tonal => (
        colors.primarySoft,
        null,
        colors.primaryText,
      ),
    };
    final isDisabled = onPressed == null;
    final fill = isDisabled && enabledFill != null
        ? colors.surfaceSecondary
        : enabledFill;
    final shadows = isDisabled ? null : enabledShadows;
    // Only the 48 px variant casts a shadow, so the decoration may span the
    // padded tap target of the smaller ones.
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const CircleBorder(),
        shadows: shadows,
      ),
      child: IconButton(
        style: IconButton.styleFrom(
          backgroundColor: fill,
          disabledBackgroundColor: fill,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        tooltip: tooltip,
        constraints: BoxConstraints.tight(Size.square(variant.diameter)),
        iconSize: variant.iconSize,
        color: foreground,
        disabledColor: colors.inkTertiary,
        icon: Icon(icon),
        onPressed: onPressed,
        focusNode: focusNode,
      ),
    );
  }
}
