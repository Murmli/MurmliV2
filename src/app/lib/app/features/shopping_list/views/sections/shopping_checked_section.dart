import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/motion/diff_sliver_list.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/components/sections/sticky_section.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/items/shopping_item.dart';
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
  final ShoppingItem Function(ShoppingItem removedItem)? latestItemOf;

  @override
  Widget build(BuildContext context) {
    final count = useLastNonEmptyCount(items.length);
    return StickySection(
      isVisible: items.isNotEmpty,
      header: ShoppingSectionToggle(
        leading: const _CheckedTile(),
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

const _checkedTileSize = CategoryTileSize.sectionHeader;
const _checkedTileFamily = CategoryTileFamily.green;

class _CheckedTile extends StatelessWidget {
  const _CheckedTile();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _checkedTileFamily.background(colors),
        borderRadius: BorderRadius.circular(_checkedTileSize.radius),
      ),
      child: SizedBox.square(
        dimension: _checkedTileSize.edge,
        child: Icon(
          Symbols.check_rounded,
          size: _checkedTileSize.iconSize,
          color: _checkedTileFamily.foreground(colors),
        ),
      ),
    );
  }
}
