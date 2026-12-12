import 'package:app/app/features/shopping_list/views/screen/shopping_list_loading_view.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_no_list_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingListLoadingView,
  path: '[Features]/Shopping list/Screen',
)
Widget defaultShoppingListLoadingView(BuildContext context) =>
    const ShoppingListLoadingView(isOffline: false);

@widgetbook.UseCase(
  name: 'Offline',
  type: ShoppingListLoadingView,
  path: '[Features]/Shopping list/Screen',
)
Widget offlineShoppingListLoadingView(BuildContext context) =>
    const ShoppingListLoadingView(isOffline: true);

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingListNoListView,
  path: '[Features]/Shopping list/Screen',
)
Widget defaultShoppingListNoListView(BuildContext context) =>
    ShoppingListNoListView(onCreateList: () {});
