import 'package:app/app/features/shopping_list/views/menus/shopping_debug_menu_section.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_list_stub_menu_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingListStubMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget defaultShoppingListStubMenuView(BuildContext context) => SheetPreview(
  builder: (context, close) => ShoppingListStubMenuView(onOpenSettings: () {}),
);

@widgetbook.UseCase(
  name: 'With debug section',
  type: ShoppingListStubMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget withDebugSectionShoppingListStubMenuView(BuildContext context) =>
    SheetPreview(
      builder: (context, close) => ShoppingListStubMenuView(
        onOpenSettings: () {},
        debugSection: const ShoppingDebugMenuSection(),
      ),
    );
