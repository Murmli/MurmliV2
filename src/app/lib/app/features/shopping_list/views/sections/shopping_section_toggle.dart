import 'package:material_ui/material_ui.dart';

import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_motion.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import 'shopping_section_rows.dart';

const double _chevronSize = 16;

class ShoppingSectionToggle extends StatelessWidget {
  const ShoppingSectionToggle({
    required this.leading,
    required this.label,
    required this.isExpanded,
    required this.onToggle,
    super.key,
  });

  final Widget leading;
  final String label;
  final bool isExpanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final collapsedTurns = Directionality.of(context) == TextDirection.rtl
        ? 0.25
        : -0.25;
    return Semantics(
      container: true,
      button: true,
      header: true,
      expanded: isExpanded,
      label: label,
      excludeSemantics: true,
      onTap: onToggle,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onToggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: kMinInteractiveDimension,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: sectionHeaderTileInset,
              ),
              child: Row(
                spacing: AppSpacing.space8,
                children: [
                  leading,
                  Expanded(
                    child: Text(
                      label,
                      style: TextTheme.of(context).titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 20 / 13,
                        color: colors.inkSecondary,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: isExpanded ? 0 : collapsedTurns,
                    duration: AppMotion.medium(context),
                    child: Icon(
                      Symbols.expand_more_rounded,
                      size: _chevronSize,
                      color: colors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
