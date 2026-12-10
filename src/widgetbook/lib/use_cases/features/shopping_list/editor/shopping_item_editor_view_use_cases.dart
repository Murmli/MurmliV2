import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/views/editor/shopping_item_editor_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _editor(ShoppingItem item) => SheetPreview(
  builder: (context, close) => ShoppingItemEditorView(
    item: item,
    categoryOrder: MarketCategory.values,
    onSave: close,
    onCancel: () => close(null),
  ),
);

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingItemEditorView,
  path: '[Features]/Shopping list/Editor',
)
Widget defaultShoppingItemEditorView(BuildContext context) =>
    _editor(openSampleItem);

@widgetbook.UseCase(
  name: 'Unit without quantity',
  type: ShoppingItemEditorView,
  path: '[Features]/Shopping list/Editor',
)
Widget unitWithoutQuantityShoppingItemEditorView(BuildContext context) =>
    _editor(
      sampleShoppingItem(
        id: 'sample-unit-without-quantity',
        name: 'Küchenrolle',
        category: MarketCategory.householdGoods,
        unitKey: 'piece',
      ),
    );

@widgetbook.UseCase(
  name: 'Invalid quantity',
  type: ShoppingItemEditorView,
  path: '[Features]/Shopping list/Editor',
)
Widget invalidQuantityShoppingItemEditorView(BuildContext context) => _editor(
  sampleShoppingItem(
    id: 'sample-invalid-quantity',
    name: openSampleItem.name,
    category: openSampleItem.category,
    quantity: 0,
    unitKey: openSampleItem.unitKey,
  ),
);

@widgetbook.UseCase(
  name: 'Unknown unit',
  type: ShoppingItemEditorView,
  path: '[Features]/Shopping list/Editor',
)
Widget unknownUnitShoppingItemEditorView(BuildContext context) => _editor(
  sampleShoppingItem(
    id: 'sample-unknown-unit',
    name: 'Petersilie',
    category: MarketCategory.vegetables,
    quantity: 3,
    unitKey: 'bunch',
  ),
);

@widgetbook.UseCase(
  name: 'Empty name',
  type: ShoppingItemEditorView,
  path: '[Features]/Shopping list/Editor',
)
Widget emptyNameShoppingItemEditorView(BuildContext context) => _editor(
  sampleShoppingItem(
    id: 'sample-empty-name',
    name: '',
    category: openSampleItem.category,
    quantity: openSampleItem.quantity,
    unitKey: openSampleItem.unitKey,
  ),
);
