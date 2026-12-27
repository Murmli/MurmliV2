import 'package:app/app/features/shopping_list/views/menus/shopping_debug_menu_section.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_list_menu_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _menu({
  required String listName,
  required int checkedItemCount,
  required int totalItemCount,
  bool withSampleItems = false,
  bool isShared = false,
}) => SheetPreview(
  builder: (context, close) => ShoppingListMenuView(
    listName: listName,
    checkedItemCount: checkedItemCount,
    totalItemCount: totalItemCount,
    onRemoveChecked: () {},
    onClearList: () {},
    onSortCategories: () {},
    onRename: () {},
    onOpenSettings: () {},
    onShareList: isShared ? null : () {},
    onOpenMembers: isShared ? () {} : null,
    onDeleteList: () {},
    debugSection: withSampleItems
        ? ShoppingDebugMenuSection(onAddSampleItems: () {}, onFillList: () {})
        : null,
  ),
);

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingListMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget defaultShoppingListMenuView(BuildContext context) => _menu(
  listName: sampleListName,
  checkedItemCount: context.knobs.int.slider(
    label: 'Checked',
    initialValue: 3,
    min: 0,
    max: 100,
  ),
  totalItemCount: context.knobs.int.slider(
    label: 'Total',
    initialValue: 12,
    min: 0,
    max: 100,
  ),
);

@widgetbook.UseCase(
  name: 'Shared',
  type: ShoppingListMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget sharedShoppingListMenuView(BuildContext context) => _menu(
  listName: sampleListName,
  checkedItemCount: 3,
  totalItemCount: 12,
  isShared: true,
);

@widgetbook.UseCase(
  name: 'Nothing to clean up',
  type: ShoppingListMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget nothingToCleanUpShoppingListMenuView(BuildContext context) =>
    _menu(listName: sampleListName, checkedItemCount: 0, totalItemCount: 0);

@widgetbook.UseCase(
  name: 'With sample items',
  type: ShoppingListMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget withSampleItemsShoppingListMenuView(BuildContext context) => _menu(
  listName: sampleListName,
  checkedItemCount: 3,
  totalItemCount: 12,
  withSampleItems: true,
);

@widgetbook.UseCase(
  name: 'Long name',
  type: ShoppingListMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget longNameShoppingListMenuView(BuildContext context) => _menu(
  listName: context.knobs.string(
    label: 'Name',
    initialValue: longSampleListName,
  ),
  checkedItemCount: 3,
  totalItemCount: 12,
);
