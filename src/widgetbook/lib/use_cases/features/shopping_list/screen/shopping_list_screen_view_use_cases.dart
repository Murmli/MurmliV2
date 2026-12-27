import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/pending_shopping_entry.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_projection.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_screen_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:murmli_widgetbook/support/shopping_list/shopping_list_demo.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _sampleLists = [
  ShoppingListSummary(
    id: 'sample-list',
    name: 'Wocheneinkauf',
    openItemCount: 0,
    itemCount: 0,
    isOwned: true,
    isShared: false,
  ),
];

Widget _screenView(
  BuildContext context, {
  List<ShoppingListSummary>? lists = _sampleLists,
  List<ShoppingItem>? items,
  List<PendingShoppingEntry> pendingEntries = const [],
  bool isOffline = false,
}) {
  final state = buildShoppingListScreenState(
    lists: lists,
    openedListId: 'sample-list',
    items: items,
    categoryOrder: MarketCategory.values,
    checkedExpanded: true,
    collapsedCategories: const {},
    heldItemIds: const {},
  );
  return ShoppingListScreenView(
    state: state,
    header: sampleShoppingListHeader(context, state),
    pendingEntries: pendingEntries,
    entryPlaceholder: context.t.shoppingList.entry.examples.first,
    isOffline: isOffline,
    onCreateList: () {},
    onSubmitEntry: (_) {},
    onToggleChecked: (_) {},
    onOpenMenu: (_) {},
    onEdit: (_) {},
    onDelete: (_) => Future.value(false),
    onToggleCategory: (_) {},
    onToggleCheckedSection: () {},
    onClearChecked: () {},
    onRefresh: () async {},
  );
}

@widgetbook.UseCase(
  name: 'Loading',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget loadingShoppingListScreenView(BuildContext context) =>
    _screenView(context, lists: null);

@widgetbook.UseCase(
  name: 'Loading offline',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget loadingOfflineShoppingListScreenView(BuildContext context) =>
    _screenView(context, lists: null, isOffline: true);

@widgetbook.UseCase(
  name: 'No list',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget noListShoppingListScreenView(BuildContext context) =>
    _screenView(context, lists: const []);

@widgetbook.UseCase(
  name: 'Parsing',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget parsingShoppingListScreenView(BuildContext context) => _screenView(
  context,
  items: [...vegetableSectionSamples, ...checkedSectionSamples],
  pendingEntries: const [
    PendingShoppingEntry(
      id: 'sample-entry',
      listId: 'sample-list',
      text: 'Hafermilch',
    ),
  ],
);
