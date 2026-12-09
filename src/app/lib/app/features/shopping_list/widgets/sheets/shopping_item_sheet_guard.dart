import 'package:flutter/scheduler.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/items/shopping_items_provider.dart';

class ShoppingItemSheetGuard extends ConsumerWidget {
  const ShoppingItemSheetGuard({
    required this.listId,
    required this.itemId,
    required this.onGone,
    required this.child,
    super.key,
  });

  final String listId;
  final String itemId;
  final VoidCallback onGone;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The dependency rebuilds the guard when a nested sheet closes, so a close
    // refused while that sheet was on top is retried.
    ModalRoute.of(context);
    final items = ref.watch(shoppingItemsProvider(listId)).value;
    if (items != null && !items.any((item) => item.id == itemId)) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          onGone();
        }
      });
    }
    return child;
  }
}
