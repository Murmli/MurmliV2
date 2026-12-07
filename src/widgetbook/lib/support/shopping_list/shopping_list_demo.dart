import 'dart:async';

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/pending_shopping_entry.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_projection.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_screen_view.dart';
import 'package:material_ui/material_ui.dart';

const _listId = 'sample-list';
const _parsingDuration = Duration(seconds: 2);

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
  var _pendingEntries = <PendingShoppingEntry>[];
  var _counter = 0;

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
  Widget build(BuildContext context) => ShoppingListScreenView(
    state: buildShoppingListScreenState(
      lists: [
        ShoppingListSummary(
          id: _listId,
          name: 'Wocheneinkauf',
          openItemCount: _items.where((item) => !item.checked).length,
          isOwned: true,
        ),
      ],
      openedListId: _listId,
      items: _items,
      categoryOrder: MarketCategory.values,
      checkedExpanded: _checkedExpanded,
    ),
    pendingEntries: _pendingEntries,
    isOffline: false,
    onCreateList: () {},
    onSubmitEntry: _submitEntry,
    onToggleChecked: _toggleChecked,
    onOpenMenu: (_) {},
    onEdit: (_) {},
    onDelete: _delete,
    onToggleCheckedSection: () =>
        setState(() => _checkedExpanded = !_checkedExpanded),
    onClearChecked: () {},
  );
}
