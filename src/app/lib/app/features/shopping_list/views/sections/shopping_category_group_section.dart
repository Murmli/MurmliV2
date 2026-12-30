import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/components/sections/sticky_section.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/categories/market_category.dart';
import '../../models/categories/shopping_category_group.dart';
import '../../models/items/shopping_item.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../categories/market_category_label.dart';
import '../categories/market_category_tile.dart';
import 'shopping_section_rows.dart';
import 'shopping_section_toggle.dart';

class ShoppingCategoryGroupSection extends HookWidget {
  const ShoppingCategoryGroupSection({
    required this.group,
    required this.isExpanded,
    required this.onToggleSection,
    required this.actions,
    this.people = const {},
    this.latestItemOf,
    super.key,
  });

  final ShoppingCategoryGroup group;
  final bool isExpanded;
  final VoidCallback onToggleSection;
  final ShoppingItemRowActions actions;

  /// The people of a shared list by member id, empty for any other list.
  final Map<String, ShoppingListMember> people;
  final ShoppingItem Function(ShoppingItem removedItem)? latestItemOf;

  @override
  Widget build(BuildContext context) {
    final count = useLastNonEmptyCount(group.items.length);
    return StickySection(
      isVisible: group.items.isNotEmpty,
      header: _Header(
        category: group.category,
        count: count,
        isExpanded: isExpanded,
        onToggle: onToggleSection,
      ),
      body: ShoppingSectionRows(
        items: group.items,
        isExpanded: isExpanded,
        variant: CardSliverVariant.elevated,
        actions: actions,
        people: people,
        latestItemOf: latestItemOf,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.category,
    required this.count,
    required this.isExpanded,
    required this.onToggle,
  });

  final MarketCategory category;
  final int count;
  final bool isExpanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: AppSpacing.space12),
    child: ShoppingSectionToggle(
      leading: MarketCategoryTile(
        category: category,
        size: CategoryTileSize.sectionHeader,
      ),
      label: context.t.shoppingList.categorySection(
        name: marketCategoryLabel(context.t, category),
        count: count,
      ),
      isExpanded: isExpanded,
      onToggle: onToggle,
    ),
  );
}
