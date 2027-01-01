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
import '../../models/items/shopping_item.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../entry/shopping_entry_field.dart';
import '../sections/shopping_category_group_section.dart';
import '../sections/shopping_checked_section.dart';
import '../sections/shopping_section_rows.dart';

class ShoppingListOpenedView extends HookWidget {
  const ShoppingListOpenedView({
    required this.header,
    required this.statusLine,
    required this.state,
    required this.entryPlaceholder,
    required this.onSubmitEntry,
    required this.itemActions,
    required this.onToggleCategory,
    required this.onToggleCheckedSection,
    required this.onClearChecked,
    required this.onRefresh,
    this.onLockedEntryTap,
    this.people = const {},
    this.waitingItemIds = const {},
    this.scrollController,
    super.key,
  });

  final Widget header;

  /// Stays at the top while [header] and the entry field scroll away.
  final Widget statusLine;
  final ShoppingListScreenOpened state;
  final String entryPlaceholder;
  final ValueChanged<String> onSubmitEntry;
  final ShoppingItemRowActions itemActions;
  final ValueChanged<MarketCategory> onToggleCategory;
  final VoidCallback onToggleCheckedSection;
  final VoidCallback onClearChecked;
  final RefreshCallback onRefresh;

  /// Locks the entry field while set.
  final VoidCallback? onLockedEntryTap;

  /// The people of a shared list by member id, empty for any other list.
  final Map<String, ShoppingListMember> people;

  /// The items marked as only on this device.
  final Set<String> waitingItemIds;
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
    ShoppingItem latestItemOf(ShoppingItem item) => itemsById[item.id] ?? item;
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: colors.primary,
      backgroundColor: colors.surface,
      child: CustomScrollView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ScrollAwayHeader(
            top: header,
            pinned: statusLine,
            bottom: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppSpacing.screenMargin,
                end: AppSpacing.screenMargin,
                top: AppSpacing.space4,
                bottom: AppSpacing.space8,
              ),
              child: ShoppingEntryField(
                placeholder: entryPlaceholder,
                onSubmitted: onSubmitEntry,
                onLockedTap: onLockedEntryTap,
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
                  top: AppSpacing.space4,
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
              waitingItemIds: waitingItemIds,
              latestItemOf: latestItemOf,
              actions: itemActions,
            ),
          ShoppingCheckedSection(
            key: const ValueKey('checked'),
            items: state.checkedItems,
            isExpanded: state.checkedExpanded,
            people: people,
            waitingItemIds: waitingItemIds,
            latestItemOf: latestItemOf,
            onToggleCheckedSection: onToggleCheckedSection,
            actions: itemActions,
          ),
          if (!isEmpty) SliverToBoxAdapter(child: SizedBox(height: bottomGap)),
        ],
      ),
    );
  }
}
