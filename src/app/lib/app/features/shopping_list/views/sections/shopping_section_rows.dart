import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/items/shopping_item.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../items/shopping_item_row.dart';

/// Centres the header tile of a section over the check circles of its rows.
const double sectionHeaderTileInset = AppSpacing.space4 + AppSpacing.space8;

int useLastNonEmptyCount(int count) {
  final lastNonEmptyCount = useRef(0);
  if (count > 0) {
    lastNonEmptyCount.value = count;
  }
  return lastNonEmptyCount.value;
}

Widget Function(BuildContext context, ShoppingItem item, int index)
shoppingItemRowBuilder({
  required Map<String, ShoppingListMember> people,
  required ValueChanged<ShoppingItem> onToggleChecked,
  required ValueChanged<ShoppingItem> onOpenMenu,
  required ValueChanged<ShoppingItem> onEdit,
  required Future<bool> Function(ShoppingItem item) onDelete,
}) {
  return (context, item, index) => ShoppingItemRow(
    item: item,
    showDivider: index > 0,
    lastChangedBy: switch (people[item.changedBy]) {
      final person? when !person.isOwn => person,
      _ => null,
    },
    onToggleChecked: () => onToggleChecked(item),
    onOpenMenu: () => onOpenMenu(item),
    onEdit: () => onEdit(item),
    onDelete: () => onDelete(item),
  );
}
