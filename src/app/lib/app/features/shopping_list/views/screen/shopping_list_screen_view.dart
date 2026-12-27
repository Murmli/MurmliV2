import 'package:material_ui/material_ui.dart';

import '../../models/categories/market_category.dart';
import '../../models/items/pending_shopping_entry.dart';
import '../../models/items/shopping_item.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import 'shopping_list_loading_view.dart';
import 'shopping_list_no_list_view.dart';
import 'shopping_list_opened_view.dart';

class ShoppingListScreenView extends StatelessWidget {
  const ShoppingListScreenView({
    required this.state,
    required this.header,
    required this.pendingEntries,
    required this.entryPlaceholder,
    required this.isOffline,
    required this.onCreateList,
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

  final ShoppingListScreenState state;

  /// Fixed above the loading and no-list views; with an opened list it is the
  /// first sliver of the list and scrolls away with it.
  final Widget header;
  final List<PendingShoppingEntry> pendingEntries;
  final String entryPlaceholder;
  final bool isOffline;
  final VoidCallback onCreateList;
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
      state: opened,
      pendingEntries: pendingEntries,
      entryPlaceholder: entryPlaceholder,
      onSubmitEntry: onSubmitEntry,
      onToggleChecked: onToggleChecked,
      onOpenMenu: onOpenMenu,
      onEdit: onEdit,
      onDelete: onDelete,
      onToggleCategory: onToggleCategory,
      onToggleCheckedSection: onToggleCheckedSection,
      onClearChecked: onClearChecked,
      onRefresh: onRefresh,
      people: people,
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
