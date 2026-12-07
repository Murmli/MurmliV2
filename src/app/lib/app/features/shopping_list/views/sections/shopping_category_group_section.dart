import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/motion/diff_sliver_list.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/components/sections/sticky_section.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_typography.dart';
import '../../models/categories/shopping_category_group.dart';
import '../../models/items/shopping_item.dart';
import '../categories/market_category_label.dart';
import '../items/shopping_item_row.dart';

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
    final lastCount = useRef(0);
    if (group.items.isNotEmpty) {
      lastCount.value = group.items.length;
    }
    return StickySection(
      isVisible: group.items.isNotEmpty,
      header: _Header(
        name: marketCategoryLabel(context.t, group.category),
        count: lastCount.value,
      ),
      body: CardSliver(
        variant: CardSliverVariant.elevated,
        sliver: DiffSliverList<ShoppingItem>(
          items: group.items,
          idOf: (item) => item.id,
          latestItemOf: latestItemOf,
          itemBuilder: (context, item, index) => ShoppingItemRow(
            item: item,
            showDivider: index > 0,
            onToggleChecked: () => onToggleChecked(item),
            onOpenMenu: () => onOpenMenu(item),
            onEdit: () => onEdit(item),
            onDelete: () => onDelete(item),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.name, required this.count});

  final String name;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: AppSpacing.space4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                name,
                style: TextTheme.of(context).titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 20 / 13,
                  color: colors.inkSecondary,
                ),
              ),
            ),
          ),
          Text(
            '$count',
            style: AppTypography.smallLabel.copyWith(color: colors.inkTertiary),
          ),
        ],
      ),
    );
  }
}
