import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/items/shopping_item.dart';
import '../items/shopping_item_row.dart';

int useLastNonEmptyCount(int count) {
  final lastNonEmptyCount = useRef(0);
  if (count > 0) {
    lastNonEmptyCount.value = count;
  }
  return lastNonEmptyCount.value;
}

Widget Function(BuildContext context, ShoppingItem item, int index)
shoppingItemRowBuilder({
  required ValueChanged<ShoppingItem> onToggleChecked,
  required ValueChanged<ShoppingItem> onOpenMenu,
  required ValueChanged<ShoppingItem> onEdit,
  required Future<bool> Function(ShoppingItem item) onDelete,
}) {
  return (context, item, index) => ShoppingItemRow(
    item: item,
    showDivider: index > 0,
    onToggleChecked: () => onToggleChecked(item),
    onOpenMenu: () => onOpenMenu(item),
    onEdit: () => onEdit(item),
    onDelete: () => onDelete(item),
  );
}
