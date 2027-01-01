import 'package:material_ui/material_ui.dart';

import '../../models/categories/market_category.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../sections/shopping_section_rows.dart';
import 'shopping_list_loading_view.dart';
import 'shopping_list_no_list_view.dart';
import 'shopping_list_opened_view.dart';

class ShoppingListScreenView extends StatelessWidget {
  const ShoppingListScreenView({
    required this.state,
    required this.header,
    required this.statusLine,
    required this.entryPlaceholder,
    required this.isOffline,
    required this.onCreateList,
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

  final ShoppingListScreenState state;

  /// Fixed above the loading and no-list views; with an opened list it shares
  /// the first sliver with [statusLine] and the entry field and scrolls away.
  final Widget header;

  /// Only shown with an opened list, where it stays at the top.
  final Widget statusLine;
  final String entryPlaceholder;
  final bool isOffline;
  final VoidCallback onCreateList;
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
  Widget build(BuildContext context) => switch (state) {
    ShoppingListScreenLoading() => _FixedHeader(
      header: header,
      child: ShoppingListLoadingView(isOffline: isOffline),
    ),
    ShoppingListScreenNoList() => _FixedHeader(
      header: header,
      child: ShoppingListNoListView(onCreateList: onCreateList),
    ),
    final ShoppingListScreenOpened opened => ShoppingListOpenedView(
      header: header,
      statusLine: statusLine,
      state: opened,
      entryPlaceholder: entryPlaceholder,
      onSubmitEntry: onSubmitEntry,
      onLockedEntryTap: onLockedEntryTap,
      itemActions: itemActions,
      onToggleCategory: onToggleCategory,
      onToggleCheckedSection: onToggleCheckedSection,
      onClearChecked: onClearChecked,
      onRefresh: onRefresh,
      people: people,
      waitingItemIds: waitingItemIds,
      scrollController: scrollController,
    ),
  };
}

class _FixedHeader extends StatelessWidget {
  const _FixedHeader({required this.header, required this.child});

  final Widget header;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      header,
      Expanded(child: child),
    ],
  );
}
