import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ui_kit/components/motion/diff_sliver_list.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/items/shopping_item.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../items/shopping_item_row.dart';

/// Centres the header tile of a section over the check circles of its rows.
const double sectionHeaderTileInset = AppSpacing.space4 + AppSpacing.space8;

typedef ShoppingItemRowActions = ({
  ValueChanged<ShoppingItem> onToggleChecked,
  ValueChanged<ShoppingItem> onOpenMenu,
  ValueChanged<ShoppingItem> onEdit,
  Future<bool> Function(ShoppingItem item) onDelete,
});

int useLastNonEmptyCount(int count) {
  final lastNonEmptyCount = useRef(0);
  if (count > 0) {
    lastNonEmptyCount.value = count;
  }
  return lastNonEmptyCount.value;
}

class ShoppingSectionRows extends StatelessWidget {
  const ShoppingSectionRows({
    required this.items,
    required this.isExpanded,
    required this.variant,
    required this.actions,
    this.people = const {},
    this.waitingItemIds = const {},
    this.latestItemOf,
    super.key,
  });

  final List<ShoppingItem> items;
  final bool isExpanded;
  final CardSliverVariant variant;
  final ShoppingItemRowActions actions;

  /// The people of a shared list by member id, empty for any other list.
  final Map<String, ShoppingListMember> people;

  /// The items marked as only on this device.
  final Set<String> waitingItemIds;
  final ShoppingItem Function(ShoppingItem removedItem)? latestItemOf;

  @override
  Widget build(BuildContext context) => CardSliver(
    variant: variant,
    inset: CardSliverInset.flush,
    sliver: DiffSliverList<ShoppingItem>(
      items: isExpanded ? items : const [],
      idOf: (item) => item.id,
      latestItemOf: latestItemOf,
      itemBuilder: (context, item, index) => ShoppingItemRow(
        item: item,
        showDivider: index > 0,
        lastChangedBy: switch (people[item.changedBy]) {
          final person? when !person.isOwn => person,
          _ => null,
        },
        isWaitingToSync: waitingItemIds.contains(item.id),
        onToggleChecked: () => actions.onToggleChecked(item),
        onOpenMenu: () => actions.onOpenMenu(item),
        onEdit: () => actions.onEdit(item),
        onDelete: () => actions.onDelete(item),
      ),
    ),
  );
}
