import 'dart:async';

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/pending_shopping_entry.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_projection.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_header_content.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_screen_view.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:app/app/ui_kit/components/navigation/screen_header.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';

const _listId = 'sample-list';
const _parsingDuration = Duration(seconds: 2);

/// What the tab shows above its list for [state]; the app builds the same
/// header from `HomeHeader`, which this package cannot reach.
Widget sampleShoppingListHeader(
  BuildContext context,
  ShoppingListScreenState state,
) {
  final translations = context.t;
  final (:title, :canOpenSwitcher) = shoppingListHeaderContent(
    translations,
    state,
  );
  return ScreenHeader(
    title: title,
    onTitleTap: canOpenSwitcher ? () {} : null,
    titleTapHint: canOpenSwitcher
        ? translations.shoppingList.lists.switchHint
        : null,
    trailing: RoundIconButton(
      icon: Symbols.more_horiz_rounded,
      tooltip: translations.shoppingList.menu.tooltip,
      onPressed: () {},
    ),
    hasBottomGap: state is! ShoppingListScreenOpened,
  );
}

Widget sampleShoppingListStatusLine(ShoppingListScreenState state) {
  final (checkedCount, totalCount) = switch (state) {
    ShoppingListScreenOpened(:final checkedItemCount, :final totalItemCount) =>
      (checkedItemCount, totalItemCount),
    _ => (0, 0),
  };
  return SyncStatusLine(
    status: SyncStatus.synced,
    waitingChangeCount: 0,
    checkedCount: checkedCount,
    totalCount: totalCount,
    onTap: () {},
  );
}

class ShoppingListDemo extends StatefulWidget {
  const ShoppingListDemo({
    required this.initialItems,
    this.initialCheckedExpanded = true,
    super.key,
  });

  final List<ShoppingItem> initialItems;
  final bool initialCheckedExpanded;

  @override
  State<ShoppingListDemo> createState() => _ShoppingListDemoState();
}

class _ShoppingListDemoState extends State<ShoppingListDemo> {
  static final _firstChange = DateTime.utc(2026, 2);

  late var _items = widget.initialItems;
  late var _checkedExpanded = widget.initialCheckedExpanded;
  var _collapsedCategories = <MarketCategory>{};
  var _pendingEntries = <PendingShoppingEntry>[];
  var _counter = 0;
  var _addedCount = 0;

  DateTime _nextChangeTime() => _firstChange.add(Duration(minutes: ++_counter));

  void _toggleChecked(ShoppingItem item) {
    final changedAt = _nextChangeTime();
    setState(() {
      _items = [
        for (final candidate in _items)
          if (candidate.id == item.id)
            candidate.copyWith(
              checked: !candidate.checked,
              changedAt: changedAt,
            )
          else
            candidate,
      ];
    });
  }

  Future<bool> _delete(ShoppingItem item) {
    setState(() {
      _items = [
        for (final candidate in _items)
          if (candidate.id != item.id) candidate,
      ];
    });
    return Future.value(true);
  }

  void _submitEntry(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final changedAt = _nextChangeTime();
    final number = _counter;
    final entry = PendingShoppingEntry(
      id: 'pending-$number',
      listId: _listId,
      text: trimmed,
    );
    setState(() => _pendingEntries = [..._pendingEntries, entry]);
    unawaited(
      Future<void>.delayed(_parsingDuration, () {
        if (!mounted) {
          return;
        }
        setState(() {
          _pendingEntries = [
            for (final pending in _pendingEntries)
              if (pending.id != entry.id) pending,
          ];
          _addedCount++;
          _items = [
            ..._items,
            ShoppingItem(
              id: 'demo-$number',
              listId: _listId,
              name: trimmed,
              quantity: null,
              unitKey: null,
              category: MarketCategory.miscellaneous,
              checked: false,
              aiPending: false,
              language: 'de',
              createdAt: changedAt,
              changedAt: changedAt,
              changedBy: null,
              recipeLink: null,
            ),
          ];
        });
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = buildShoppingListScreenState(
      lists: [
        ShoppingListSummary(
          id: _listId,
          name: 'Wocheneinkauf',
          openItemCount: _items.where((item) => !item.checked).length,
          itemCount: _items.length,
          isOwned: true,
          isShared: false,
        ),
      ],
      openedListId: _listId,
      items: _items,
      categoryOrder: MarketCategory.values,
      checkedExpanded: _checkedExpanded,
      collapsedCategories: _collapsedCategories,
      heldItemIds: const {},
    );
    final examples = context.t.shoppingList.entry.examples;
    return ShoppingListScreenView(
      state: state,
      header: sampleShoppingListHeader(context, state),
      statusLine: sampleShoppingListStatusLine(state),
      pendingEntries: _pendingEntries,
      entryPlaceholder: examples[_addedCount % examples.length],
      isOffline: false,
      onCreateList: () {},
      onSubmitEntry: _submitEntry,
      itemActions: (
        onToggleChecked: _toggleChecked,
        onOpenMenu: (_) {},
        onEdit: (_) {},
        onDelete: _delete,
      ),
      onToggleCategory: (category) => setState(
        () => _collapsedCategories = _collapsedCategories.contains(category)
            ? _collapsedCategories.difference({category})
            : {..._collapsedCategories, category},
      ),
      onToggleCheckedSection: () =>
          setState(() => _checkedExpanded = !_checkedExpanded),
      onClearChecked: () {},
      onRefresh: () => Future<void>.delayed(const Duration(seconds: 1)),
    );
  }
}
