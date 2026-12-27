import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/motion/diff_sliver_list.dart';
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
    required this.onToggleChecked,
    required this.onOpenMenu,
    required this.onEdit,
    required this.onDelete,
    this.people = const {},
    this.latestItemOf,
    super.key,
  });

  final List<ShoppingItem> items;
  final bool isExpanded;
  final VoidCallback onToggleCheckedSection;
  final ValueChanged<ShoppingItem> onToggleChecked;
  final ValueChanged<ShoppingItem> onOpenMenu;
  final ValueChanged<ShoppingItem> onEdit;
  final Future<bool> Function(ShoppingItem item) onDelete;

  /// The people of a shared list by member id, empty for any other list.
  final Map<String, ShoppingListMember> people;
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
      body: CardSliver(
        variant: CardSliverVariant.tinted,
        startInset: CardSliverStartInset.flush,
        sliver: DiffSliverList<ShoppingItem>(
          items: isExpanded ? items : const [],
          idOf: (item) => item.id,
          latestItemOf: latestItemOf,
          itemBuilder: shoppingItemRowBuilder(
            people: people,
            onToggleChecked: onToggleChecked,
            onOpenMenu: onOpenMenu,
            onEdit: onEdit,
            onDelete: onDelete,
          ),
        ),
      ),
    );
  }
}
