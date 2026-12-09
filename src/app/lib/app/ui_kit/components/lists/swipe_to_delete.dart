import 'package:material_ui/material_ui.dart';

import '../../foundations/app_spacing.dart';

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
      confirmDismiss: (_) => onDelete(),
      background: ColoredBox(
        color: colorScheme.errorContainer,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.space16),
            child: Icon(
              Icons.delete_outline,
              color: colorScheme.onErrorContainer,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
