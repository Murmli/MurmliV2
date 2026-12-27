import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/navigation/scroll_away_header.dart';
import '../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../ui_kit/components/status_message.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/categories/displayed_category_order.dart';
import '../../models/categories/market_category.dart';
import '../../models/categories/shopping_category_group.dart';
import '../../models/items/pending_shopping_entry.dart';
import '../../models/items/shopping_item.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../entry/shopping_entry_field.dart';
import '../sections/shopping_category_group_section.dart';
import '../sections/shopping_checked_section.dart';

class ShoppingListOpenedView extends HookWidget {
  const ShoppingListOpenedView({
    required this.header,
    required this.state,
    required this.pendingEntries,
    required this.entryPlaceholder,
    required this.onSubmitEntry,
    required this.onToggleChecked,
    required this.onOpenMenu,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleCategory,
    required this.onToggleCheckedSection,
    required this.onClearChecked,
    required this.onRefresh,
    this.people = const {},
    this.scrollController,
    super.key,
  });

  final Widget header;
  final ShoppingListScreenOpened state;
  final List<PendingShoppingEntry> pendingEntries;
  final String entryPlaceholder;
  final ValueChanged<String> onSubmitEntry;
  final ValueChanged<ShoppingItem> onToggleChecked;
  final ValueChanged<ShoppingItem> onOpenMenu;
  final ValueChanged<ShoppingItem> onEdit;
  final Future<bool> Function(ShoppingItem item) onDelete;
  final ValueChanged<MarketCategory> onToggleCategory;
  final VoidCallback onToggleCheckedSection;
  final VoidCallback onClearChecked;
  final RefreshCallback onRefresh;

  /// The people of a shared list by member id, empty for any other list.
  final Map<String, ShoppingListMember> people;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList;
    final previousOrder = useRef<List<MarketCategory>>(MarketCategory.values);
    final order = displayedCategoryOrder(
      previous: previousOrder.value,
      visible: [for (final group in state.groups) group.category],
    );
    previousOrder.value = order;
    final itemsByCategory = {
      for (final group in state.groups) group.category: group.items,
    };
    final itemsById = {
      for (final item in [
        for (final group in state.groups) ...group.items,
        ...state.checkedItems,
      ])
        item.id: item,
    };
    final isEmpty = state.totalItemCount == 0;
    final bottomGap = MediaQuery.paddingOf(context).bottom + AppSpacing.space16;
    final colors = context.colors;
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: colors.primary,
      backgroundColor: colors.surface,
      child: CustomScrollView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ScrollAwayHeader(child: header),
          PinnedHeaderSliver(
            child: ColoredBox(
              color: colors.background,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppSpacing.screenMargin,
                  end: AppSpacing.screenMargin,
                  bottom: AppSpacing.space12,
                ),
                child: ShoppingEntryField(
                  checkedCount: state.checkedItemCount,
                  totalCount: state.totalItemCount,
                  pendingEntries: pendingEntries,
                  placeholder: entryPlaceholder,
                  onSubmitted: onSubmitEntry,
                ),
              ),
            ),
          ),
          if (isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsetsDirectional.only(bottom: bottomGap),
                child: StatusMessage(
                  icon: Symbols.shopping_cart_rounded,
                  title: translations.empty.title,
                  hint: translations.empty.hint,
                ),
              ),
            )
          else if (state.openItemCount == 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppSpacing.screenMargin,
                  end: AppSpacing.screenMargin,
                  bottom: AppSpacing.space12,
                ),
                child: InlineNotice(
                  icon: Symbols.check_circle_rounded,
                  title: translations.allChecked.title,
                  message: translations.allChecked.hint,
                  actionLabel: translations.allChecked.removeChecked,
                  onAction: onClearChecked,
                ),
              ),
            ),
          for (final category in order)
            ShoppingCategoryGroupSection(
              key: ValueKey(category),
              group: ShoppingCategoryGroup(
                category: category,
                items: itemsByCategory[category] ?? const [],
              ),
              isExpanded: !state.collapsedCategories.contains(category),
              onToggleSection: () => onToggleCategory(category),
              people: people,
              latestItemOf: (item) => itemsById[item.id] ?? item,
              onToggleChecked: onToggleChecked,
              onOpenMenu: onOpenMenu,
              onEdit: onEdit,
              onDelete: onDelete,
            ),
          ShoppingCheckedSection(
            key: const ValueKey('checked'),
            items: state.checkedItems,
            isExpanded: state.checkedExpanded,
            people: people,
            latestItemOf: (item) => itemsById[item.id] ?? item,
            onToggleCheckedSection: onToggleCheckedSection,
            onToggleChecked: onToggleChecked,
            onOpenMenu: onOpenMenu,
            onEdit: onEdit,
            onDelete: onDelete,
          ),
          if (!isEmpty) SliverToBoxAdapter(child: SizedBox(height: bottomGap)),
        ],
      ),
    );
  }
}
