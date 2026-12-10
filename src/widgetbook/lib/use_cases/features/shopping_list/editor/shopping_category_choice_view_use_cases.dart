import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/editor/shopping_category_choice_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _choice(MarketCategory selected) => SheetPreview(
  builder: (context, close) => ShoppingCategoryChoiceView(
    order: MarketCategory.values,
    selected: selected,
    onSelected: close,
  ),
);

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingCategoryChoiceView,
  path: '[Features]/Shopping list/Editor',
)
Widget defaultShoppingCategoryChoiceView(BuildContext context) =>
    _choice(MarketCategory.dairy);

@widgetbook.UseCase(
  name: 'Last selected',
  type: ShoppingCategoryChoiceView,
  path: '[Features]/Shopping list/Editor',
)
Widget lastSelectedShoppingCategoryChoiceView(BuildContext context) =>
    _choice(MarketCategory.miscellaneous);
