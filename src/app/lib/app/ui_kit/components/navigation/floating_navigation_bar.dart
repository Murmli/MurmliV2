import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_haptics.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_typography.dart';
import 'floating_navigation_item.dart';

export 'floating_navigation_item.dart';

const _barMinimumHeight = 68.0;
const _itemMinimumHeight = 60.0;
const _indicatorWidth = 52.0;
const _indicatorHeight = 30.0;
const _prominentMinimumWidth = 72.0;
const _prominentLift = Offset(0, -9);
const _prominentDiameter = 56.0;
const _prominentGlowAlpha = 0.55;
const _prominentGlowOffset = Offset(0, 10);
const _prominentGlowBlurRadius = 20.0;
const _prominentGlowSpreadRadius = -6.0;
const _prominentSelectionRingSpreadRadius = 4.0;
const _prominentSelectionGapSpreadRadius = 2.0;
const _labelMaximumTextScale = 1.3;

/// The label of a prominent item is announced but not shown.
class FloatingNavigationBar extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  FloatingNavigationBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  }) : assert(items.length >= 2, 'a bar needs at least two items'),
       assert(
         selectedIndex >= 0 && selectedIndex < items.length,
         'selectedIndex lies within items',
       );

  final List<FloatingNavigationItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  void _select(int index) {
    if (index != selectedIndex) {
      unawaited(AppHaptics.selection());
    }
    onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _labelMaximumTextScale,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: AppSpacing.space20),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.space16,
            AppSpacing.space16,
            AppSpacing.space16,
            0,
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: _barMinimumHeight),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpacing.space8,
            ),
            decoration: ShapeDecoration(
              color: colors.surface,
              shape: StadiumBorder(side: BorderSide(color: colors.line)),
              shadows: colors.navigationShadow,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Row(
                spacing: AppSpacing.space4,
                children: [
                  for (final (index, item) in items.indexed)
                    switch (item.variant) {
                      FloatingNavigationItemVariant.standard => Expanded(
                        child: _StandardItemButton(
                          item: item,
                          isSelected: index == selectedIndex,
                          onPressed: () => _select(index),
                        ),
                      ),
                      FloatingNavigationItemVariant.prominent =>
                        _ProminentItemButton(
                          item: item,
                          isSelected: index == selectedIndex,
                          onPressed: () => _select(index),
                        ),
                    },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StandardItemButton extends StatelessWidget {
  const _StandardItemButton({
    required this.item,
    required this.isSelected,
    required this.onPressed,
  });

  final FloatingNavigationItem item;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foregroundColor = isSelected
        ? colors.primaryText
        : colors.inkTertiary;
    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      excludeSemantics: true,
      onTap: onPressed,
      child: InkWell(
        onTap: onPressed,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _itemMinimumHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppSpacing.space4,
            children: [
              AnimatedContainer(
                duration: AppMotion.short(context),
                width: _indicatorWidth,
                height: _indicatorHeight,
                decoration: ShapeDecoration(
                  color: isSelected ? colors.primarySoft : Colors.transparent,
                  shape: const StadiumBorder(),
                ),
                child: Icon(
                  item.icon,
                  size: AppIconSize.medium,
                  fill: isSelected ? 1 : 0,
                  color: foregroundColor,
                ),
              ),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.smallLabel.copyWith(
                  fontWeight: FontWeight.w700,
                  color: foregroundColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProminentItemButton extends StatelessWidget {
  const _ProminentItemButton({
    required this.item,
    required this.isSelected,
    required this.onPressed,
  });

  final FloatingNavigationItem item;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final glowColor = colors.primary.withValues(alpha: _prominentGlowAlpha);
    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      excludeSemantics: true,
      onTap: onPressed,
      child: InkWell(
        onTap: onPressed,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: _prominentMinimumWidth,
            minHeight: _itemMinimumHeight,
          ),
          child: Center(
            heightFactor: 1,
            child: Transform.translate(
              offset: _prominentLift,
              child: AnimatedContainer(
                duration: AppMotion.short(context),
                width: _prominentDiameter,
                height: _prominentDiameter,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: glowColor,
                      offset: _prominentGlowOffset,
                      blurRadius: _prominentGlowBlurRadius,
                      spreadRadius: _prominentGlowSpreadRadius,
                    ),
                    BoxShadow(
                      color: isSelected
                          ? colors.primaryText
                          : Colors.transparent,
                      spreadRadius: _prominentSelectionRingSpreadRadius,
                    ),
                    BoxShadow(
                      color: isSelected ? colors.surface : Colors.transparent,
                      spreadRadius: _prominentSelectionGapSpreadRadius,
                    ),
                  ],
                ),
                child: Icon(
                  item.icon,
                  size: AppIconSize.large,
                  fill: 1,
                  color: colors.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
