part of 'floating_navigation_bar.dart';

class _ItemButton extends StatelessWidget {
  const _ItemButton({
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
    final isProminent = item.variant == FloatingNavigationItemVariant.prominent;
    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      hint: item.backToTopHint,
      excludeSemantics: true,
      onTap: onPressed,
      child: InkWell(
        onTap: onPressed,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: isProminent ? _prominentMinimumWidth : 0,
            minHeight: _itemMinimumHeight,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppSpacing.space4,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(
                    width: isProminent ? _prominentDiameter : _indicatorWidth,
                    height: _indicatorHeight,
                    child: isProminent
                        ? OverflowBox(
                            maxHeight: _prominentDiameter,
                            alignment: AlignmentDirectional.bottomCenter,
                            child: _ProminentCircle(
                              icon: item.icon,
                              isSelected: isSelected,
                            ),
                          )
                        : AnimatedContainer(
                            duration: AppMotion.short(context),
                            decoration: ShapeDecoration(
                              color: isSelected
                                  ? colors.primarySoft
                                  : Colors.transparent,
                              shape: const StadiumBorder(),
                            ),
                            child: Icon(
                              item.icon,
                              size: AppIconSize.medium,
                              fill: isSelected ? 1 : 0,
                              color: foregroundColor,
                            ),
                          ),
                  ),
                  if (item.backToTopHint != null)
                    const PositionedDirectional(
                      top: _badgeTop,
                      end: _badgeEnd,
                      child: _BackToTopBadge(),
                    ),
                ],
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

class _BackToTopBadge extends StatelessWidget {
  const _BackToTopBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: _badgeDiameter,
      height: _badgeDiameter,
      decoration: BoxDecoration(
        color: colors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: colors.surface, width: _badgeRingWidth),
      ),
      child: Icon(
        Symbols.arrow_upward_rounded,
        size: _badgeIconSize,
        fill: 1,
        color: colors.onPrimary,
      ),
    );
  }
}
