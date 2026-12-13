import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/motion/diff_sliver_list.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/components/sections/sticky_section.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/categories/market_category.dart';
import '../../models/categories/shopping_category_group.dart';
import '../../models/items/shopping_item.dart';
import '../categories/market_category_appearance.dart';
import '../categories/market_category_label.dart';
import 'shopping_section_rows.dart';

class ShoppingCategoryGroupSection extends HookWidget {
  const ShoppingCategoryGroupSection({
    required this.group,
    required this.onToggleChecked,
    required this.onOpenMenu,
    required this.onEdit,
    required this.onDelete,
    this.latestItemOf,
    super.key,
  });

  final ShoppingCategoryGroup group;
  final ValueChanged<ShoppingItem> onToggleChecked;
  final ValueChanged<ShoppingItem> onOpenMenu;
  final ValueChanged<ShoppingItem> onEdit;
  final Future<bool> Function(ShoppingItem item) onDelete;
  final ShoppingItem Function(ShoppingItem removedItem)? latestItemOf;

  @override
  Widget build(BuildContext context) {
    final count = useLastNonEmptyCount(group.items.length);
    return StickySection(
      isVisible: group.items.isNotEmpty,
      header: _Header(category: group.category, count: count),
      body: CardSliver(
        variant: CardSliverVariant.elevated,
        startInset: CardSliverStartInset.flush,
        sliver: DiffSliverList<ShoppingItem>(
          items: group.items,
          idOf: (item) => item.id,
          latestItemOf: latestItemOf,
          itemBuilder: shoppingItemRowBuilder(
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

class _Header extends StatelessWidget {
  const _Header({required this.category, required this.count});

  final MarketCategory category;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: sectionHeaderTileInset,
        end: AppSpacing.space4,
      ),
      child: Row(
        spacing: AppSpacing.space8,
        children: [
          CategoryTile(
            family: category.tileFamily,
            iconAsset: category.iconAsset,
            size: CategoryTileSize.sectionHeader,
          ),
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                context.t.shoppingList.categorySection(
                  name: marketCategoryLabel(context.t, category),
                  count: count,
                ),
                style: TextTheme.of(context).titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 20 / 13,
                  color: context.colors.inkSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
