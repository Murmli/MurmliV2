import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_projection.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_opened_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:murmli_widgetbook/support/shopping_list/shopping_list_demo.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingListOpenedView,
  path: '[Features]/Shopping list/Screen',
)
Widget defaultShoppingListOpenedView(BuildContext context) {
  final state = buildShoppingListScreenState(
    lists: const [
      ShoppingListSummary(
        id: 'sample-list',
        name: 'Wocheneinkauf',
        openItemCount: 0,
        itemCount: 0,
        isOwned: true,
        isShared: false,
      ),
    ],
    openedListId: 'sample-list',
    items: [
      ...vegetableSectionSamples,
      ...quantityFormatSamples,
      ...checkedSectionSamples,
    ],
    categoryOrder: MarketCategory.values,
    checkedExpanded: true,
    collapsedCategories: const {},
    heldItemIds: const {},
  ) as ShoppingListScreenOpened;
  return ShoppingListOpenedView(
    header: sampleShoppingListHeader(context, state),
    state: state,
    pendingEntries: const [],
    entryPlaceholder: context.t.shoppingList.entry.examples.first,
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
