import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_haptics.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';

class SwipeToDelete extends StatelessWidget {
  const SwipeToDelete({required this.child, required this.onDelete, super.key});

  final Widget child;
  final Future<bool> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return Dismissible(
      // Keys only need to be unique among siblings; this Dismissible has none.
      key: const ValueKey<String>('swipe-to-delete'),
      direction: DismissDirection.endToStart,
      resizeDuration: null,
      onUpdate: (details) {
        if (details.reached && !details.previousReached) {
          unawaited(AppHaptics.threshold());
        }
      },
      confirmDismiss: (_) => onDelete(),
      background: ColoredBox(
        color: colorScheme.errorContainer,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.space16),
            child: Icon(
              Symbols.delete_rounded,
              color: colorScheme.onErrorContainer,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
