import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/motion/diff_sliver_list.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/components/sections/sticky_section.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_motion.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/items/shopping_item.dart';
import '../items/shopping_item_row.dart';

class ShoppingCheckedSection extends HookWidget {
  const ShoppingCheckedSection({
    required this.items,
    required this.isExpanded,
    required this.onToggleCheckedSection,
    required this.onClearChecked,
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
  final VoidCallback onClearChecked;
  final ValueChanged<ShoppingItem> onToggleChecked;
  final ValueChanged<ShoppingItem> onOpenMenu;
  final ValueChanged<ShoppingItem> onEdit;
  final Future<bool> Function(ShoppingItem item) onDelete;
  final ShoppingItem Function(ShoppingItem removedItem)? latestItemOf;

  @override
  Widget build(BuildContext context) {
    final lastCount = useRef(0);
    if (items.isNotEmpty) {
      lastCount.value = items.length;
    }
    return StickySection(
      isVisible: items.isNotEmpty,
      header: _Header(
        count: lastCount.value,
        isExpanded: isExpanded,
        onToggle: onToggleCheckedSection,
        onClear: onClearChecked,
      ),
      body: CardSliver(
        variant: CardSliverVariant.tinted,
        sliver: DiffSliverList<ShoppingItem>(
          items: isExpanded ? items : const [],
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
  const _Header({
    required this.count,
    required this.isExpanded,
    required this.onToggle,
    required this.onClear,
  });

  final int count;
  final bool isExpanded;
  final VoidCallback onToggle;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final translations = context.t.shoppingList;
    final label = translations.checkedSection(count: count);
    final collapsedTurns = Directionality.of(context) == TextDirection.rtl
        ? 0.25
        : -0.25;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            container: true,
            button: true,
            header: true,
            expanded: isExpanded,
            label: label,
            excludeSemantics: true,
            onTap: onToggle,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onToggle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.space4,
                    ),
                    child: Row(
                      spacing: 6,
                      children: [
                        AnimatedRotation(
                          turns: isExpanded ? 0 : collapsedTurns,
                          duration: AppMotion.short(context),
                          child: Icon(
                            Icons.expand_more,
                            size: 16,
                            color: colors.inkSecondary,
                          ),
                        ),
                        Text(
                          label,
                          style: TextTheme.of(context).titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 20 / 13,
                            color: colors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
          ),
          onPressed: onClear,
          child: Text(translations.checkedSectionClear),
        ),
      ],
    );
  }
}
