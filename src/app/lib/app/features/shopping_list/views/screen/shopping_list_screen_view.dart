import 'package:material_ui/material_ui.dart';

import '../../models/items/pending_shopping_entry.dart';
import '../../models/items/shopping_item.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import 'shopping_list_loading_view.dart';
import 'shopping_list_no_list_view.dart';
import 'shopping_list_opened_view.dart';

class ShoppingListScreenView extends StatelessWidget {
  const ShoppingListScreenView({
    required this.state,
    required this.pendingEntries,
    required this.isOffline,
    required this.onCreateList,
    required this.onSubmitEntry,
    required this.onToggleChecked,
    required this.onOpenMenu,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleCheckedSection,
    required this.onClearChecked,
    super.key,
  });

  final ShoppingListScreenState state;
  final List<PendingShoppingEntry> pendingEntries;
  final bool isOffline;
  final VoidCallback onCreateList;
  final ValueChanged<String> onSubmitEntry;
  final ValueChanged<ShoppingItem> onToggleChecked;
  final ValueChanged<ShoppingItem> onOpenMenu;
  final ValueChanged<ShoppingItem> onEdit;
  final Future<bool> Function(ShoppingItem item) onDelete;
  final VoidCallback onToggleCheckedSection;
  final VoidCallback onClearChecked;

  @override
  Widget build(BuildContext context) => switch (state) {
    ShoppingListScreenLoading() => ShoppingListLoadingView(
      isOffline: isOffline,
    ),
    ShoppingListScreenNoList() => ShoppingListNoListView(
      onCreateList: onCreateList,
    ),
    final ShoppingListScreenOpened opened => ShoppingListOpenedView(
      state: opened,
      pendingEntries: pendingEntries,
      onSubmitEntry: onSubmitEntry,
      onToggleChecked: onToggleChecked,
      onOpenMenu: onOpenMenu,
      onEdit: onEdit,
      onDelete: onDelete,
      onToggleCheckedSection: onToggleCheckedSection,
      onClearChecked: onClearChecked,
    ),
  };
}
