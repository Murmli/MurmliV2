import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_typography.dart';

enum FloatingNavigationItemVariant { standard, prominent }

class FloatingNavigationItem {
  const FloatingNavigationItem({
    required this.icon,
    required this.label,
    this.variant = FloatingNavigationItemVariant.standard,
  });

  final IconData icon;
  final String label;
  final FloatingNavigationItemVariant variant;
}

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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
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
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space8,
          ),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadius.navigationBar),
            border: Border.all(color: colors.line),
            boxShadow: colors.navigationShadow,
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
                        icon: item.icon,
                        label: item.label,
                        isSelected: index == selectedIndex,
                        onPressed: () => onSelected(index),
                      ),
                    ),
                    FloatingNavigationItemVariant.prominent =>
                      _ProminentItemButton(
                        icon: item.icon,
                        label: item.label,
                        isSelected: index == selectedIndex,
                        onPressed: () => onSelected(index),
                      ),
                  },
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StandardItemButton extends StatelessWidget {
  const _StandardItemButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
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
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.navigationTab),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppSpacing.space4,
            children: [
              AnimatedContainer(
                duration: AppMotion.short(context),
                width: 52,
                height: 30,
                decoration: BoxDecoration(
                  color: isSelected ? colors.primarySoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(
                    AppRadius.navigationIndicator,
                  ),
                ),
                child: Icon(icon, size: 22, color: foregroundColor),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(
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
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.navigationTab),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 72, minHeight: 60),
          child: Center(
            heightFactor: 1,
            child: Transform.translate(
              offset: const Offset(0, -9),
              child: AnimatedContainer(
                duration: AppMotion.short(context),
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.55),
                      offset: const Offset(0, 10),
                      blurRadius: 20,
                      spreadRadius: -6,
                    ),
                    BoxShadow(
                      color: isSelected
                          ? colors.primarySoft
                          : Colors.transparent,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Icon(icon, size: 26, color: colors.onPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
