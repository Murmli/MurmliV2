import 'package:app/app/features/shopping_list/views/menus/shopping_debug_menu_section.dart';
import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _section(ShoppingDebugMenuSection section) => SheetPreview(
  builder: (context, close) => BottomSheetFrame(
    title: context.t.shoppingList.defaultName,
    child: section,
  ),
);

@widgetbook.UseCase(
  name: 'Enabled',
  type: ShoppingDebugMenuSection,
  path: '[Features]/Shopping list/Menus',
)
Widget enabledShoppingDebugMenuSection(BuildContext context) => _section(
  ShoppingDebugMenuSection(onAddSampleItems: () {}, onFillList: () {}),
);

@widgetbook.UseCase(
  name: 'Disabled',
  type: ShoppingDebugMenuSection,
  path: '[Features]/Shopping list/Menus',
)
Widget disabledShoppingDebugMenuSection(BuildContext context) =>
    _section(const ShoppingDebugMenuSection());
