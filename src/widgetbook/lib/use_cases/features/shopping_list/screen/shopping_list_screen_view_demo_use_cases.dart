import 'package:app/app/features/shopping_list/views/screen/shopping_list_screen_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_lists.dart';
import 'package:murmli_widgetbook/support/shopping_list/shopping_list_demo.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Empty',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget emptyShoppingListDemo(BuildContext context) =>
    const ShoppingListDemo(initialItems: []);

@widgetbook.UseCase(
  name: 'Filled',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget filledShoppingListDemo(BuildContext context) =>
    ShoppingListDemo(initialItems: filledSampleItems);

@widgetbook.UseCase(
  name: 'All checked',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget allCheckedShoppingListDemo(BuildContext context) =>
    ShoppingListDemo(initialItems: allCheckedSampleItems);

@widgetbook.UseCase(
  name: 'Checked collapsed',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget checkedCollapsedShoppingListDemo(BuildContext context) =>
    ShoppingListDemo(
      initialItems: filledSampleItems,
      initialCheckedExpanded: false,
    );

@widgetbook.UseCase(
  name: 'Many items',
  type: ShoppingListScreenView,
  path: '[Features]/Shopping list/Screen',
)
Widget manyItemsShoppingListDemo(BuildContext context) =>
    ShoppingListDemo(initialItems: manySampleItems(1000));
