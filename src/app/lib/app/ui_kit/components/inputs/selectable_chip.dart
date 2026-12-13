import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';

const _minimumHeight = 44.0;
const _minimumWidth = 48.0;
const _horizontalPadding = 14.0;
const _horizontalPaddingWithIcon = 12.0;
const _iconSize = 14.0;
const _borderWidth = 1.0;

class SelectableChip extends StatelessWidget {
  const SelectableChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.trailingIcon,
    this.semanticsLabel,
    super.key,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final IconData? trailingIcon;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labelStyle = TextTheme.of(context).labelLarge!;
    final unselectedStyle = labelStyle.copyWith(
      color: colors.ink,
      fontWeight: FontWeight.w600,
    );
    final selectedStyle = labelStyle.copyWith(
      color: colors.primaryText,
      fontWeight: FontWeight.w700,
    );
    final icon = trailingIcon;
    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label: semanticsLabel ?? label,
      onTap: onTap,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: isSelected ? 1 : 0),
        duration: AppMotion.short(context),
        curve: AppMotion.curve,
        builder: (context, selection, _) {
          final textStyle = TextStyle.lerp(
            unselectedStyle,
            selectedStyle,
            selection,
          )!;
          return Material(
            color: Color.lerp(colors.surface, colors.primarySoft, selection),
            shape: StadiumBorder(
              side: BorderSide(
                color: Color.lerp(colors.line, colors.primaryText, selection)!,
                width: _borderWidth,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: _minimumWidth,
                  minHeight: _minimumHeight,
                ),
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: icon == null
                        ? _horizontalPadding
                        : _horizontalPaddingWithIcon,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: AppSpacing.space4,
                    children: [
                      Flexible(child: Text(label, style: textStyle)),
                      if (icon != null)
                        Icon(icon, size: _iconSize, color: textStyle.color),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
