import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/components/sections/sticky_section.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/items/shopping_item.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import 'shopping_section_rows.dart';
import 'shopping_section_toggle.dart';

class ShoppingCheckedSection extends HookWidget {
  const ShoppingCheckedSection({
    required this.items,
    required this.isExpanded,
    required this.onToggleCheckedSection,
    required this.actions,
    this.people = const {},
    this.waitingItemIds = const {},
    this.latestItemOf,
    super.key,
  });

  final List<ShoppingItem> items;
  final bool isExpanded;
  final VoidCallback onToggleCheckedSection;
  final ShoppingItemRowActions actions;

  /// The people of a shared list by member id, empty for any other list.
  final Map<String, ShoppingListMember> people;

  /// The items marked as only on this device.
  final Set<String> waitingItemIds;
  final ShoppingItem Function(ShoppingItem removedItem)? latestItemOf;

  @override
  Widget build(BuildContext context) {
    final count = useLastNonEmptyCount(items.length);
    return StickySection(
      isVisible: items.isNotEmpty,
      header: ShoppingSectionToggle(
        leading: const CategoryTile.symbol(
          family: CategoryTileFamily.green,
          symbol: Symbols.check_rounded,
          size: CategoryTileSize.sectionHeader,
        ),
        label: context.t.shoppingList.checkedSection(count: count),
        isExpanded: isExpanded,
        onToggle: onToggleCheckedSection,
      ),
      body: ShoppingSectionRows(
        items: items,
        isExpanded: isExpanded,
        variant: CardSliverVariant.tinted,
        actions: actions,
        people: people,
        waitingItemIds: waitingItemIds,
        latestItemOf: latestItemOf,
      ),
    );
  }
}
