import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_haptics.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';

class SwipeActions extends StatelessWidget {
  const SwipeActions({
    required this.child,
    required this.onDelete,
    this.onCheck,
    this.checkLabel,
    super.key,
  }) : assert(
         (onCheck == null) == (checkLabel == null),
         'onCheck and checkLabel come together',
       );

  final Widget child;
  final Future<bool> Function() onDelete;
  final VoidCallback? onCheck;
  final String? checkLabel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final deleteBackground = _SwipeBackground(
      alignment: AlignmentDirectional.centerEnd,
      color: colorScheme.errorContainer,
      foreground: colorScheme.onErrorContainer,
      icon: Symbols.delete_rounded,
    );
    final check = onCheck;
    return Dismissible(
      // Keys only need to be unique among siblings; this Dismissible has none.
      key: const ValueKey<String>('swipe-actions'),
      direction: check == null
          ? DismissDirection.endToStart
          : DismissDirection.horizontal,
      resizeDuration: null,
      onUpdate: (details) {
        if (details.reached && !details.previousReached) {
          unawaited(AppHaptics.threshold());
        }
      },
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          check?.call();
          return false;
        }
        return onDelete();
      },
      background: check == null
          ? deleteBackground
          : _SwipeBackground(
              alignment: AlignmentDirectional.centerStart,
              color: context.colors.onTarget,
              foreground: context.colors.surface,
              icon: Symbols.check_rounded,
              label: checkLabel,
            ),
      secondaryBackground: check == null ? null : deleteBackground,
      child: child,
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.alignment,
    required this.color,
    required this.foreground,
    required this.icon,
    this.label,
  });

  final AlignmentDirectional alignment;
  final Color color;
  final Color foreground;
  final IconData icon;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final text = label;
    return ColoredBox(
      color: color,
      child: Align(
        alignment: alignment,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space16,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.space8,
            children: [
              Icon(icon, color: foreground),
              if (text != null)
                Flexible(
                  child: Text(
                    text,
                    style: TextTheme.of(context).labelLarge
                        ?.copyWith(color: foreground),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
