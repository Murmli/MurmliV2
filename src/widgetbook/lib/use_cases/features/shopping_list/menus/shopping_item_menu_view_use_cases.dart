import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_last_change.dart';
import 'package:app/app/features/shopping_list/models/time/relative_day.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_item_menu_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _menu(
  ShoppingItem item, {
  ShoppingItemLastChange? lastChange,
  bool isWaitingToSync = false,
}) => SheetPreview(
  builder: (context, close) => ShoppingItemMenuView(
    item: item,
    lastChange: lastChange,
    isWaitingToSync: isWaitingToSync,
    onEdit: () {},
    onChangeCategory: () {},
    onDelete: () {},
  ),
);

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingItemMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget defaultShoppingItemMenuView(BuildContext context) =>
    _menu(openSampleItem);

@widgetbook.UseCase(
  name: 'Last change',
  type: ShoppingItemMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget lastChangeShoppingItemMenuView(BuildContext context) => _menu(
  openSampleItem,
  lastChange: ShoppingItemLastChange(
    person: context.knobs.boolean(label: 'Changed by the own person')
        ? sampleMembers(1).single
        : sampleOtherMember,
    localTime: DateTime(2026, 1, 1, 14, 5),
    day: context.knobs.object.dropdown(
      label: 'Day',
      options: RelativeDay.values,
      labelBuilder: (day) => day.name,
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Markers',
  type: ShoppingItemMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget markersShoppingItemMenuView(BuildContext context) => _menu(
  sampleShoppingItem(
    id: 'sample-markers',
    name: sampleRawText,
    aiPending: context.knobs.boolean(
      label: 'Waiting for the AI',
      initialValue: true,
    ),
    checked: context.knobs.boolean(label: 'Checked'),
  ),
  isWaitingToSync: context.knobs.boolean(
    label: 'Only on this device',
    initialValue: true,
  ),
);

@widgetbook.UseCase(
  name: 'With recipe',
  type: ShoppingItemMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget withRecipeShoppingItemMenuView(BuildContext context) =>
    _menu(recipeSampleItem);

@widgetbook.UseCase(
  name: 'No quantity',
  type: ShoppingItemMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget noQuantityShoppingItemMenuView(BuildContext context) => _menu(
  sampleShoppingItem(
    id: 'sample-no-quantity',
    name: openSampleItem.name,
    category: openSampleItem.category,
  ),
);

@widgetbook.UseCase(
  name: 'Long name',
  type: ShoppingItemMenuView,
  path: '[Features]/Shopping list/Menus',
)
Widget longNameShoppingItemMenuView(BuildContext context) {
  final name = context.knobs.string(
    label: 'Name',
    initialValue: sampleLongName,
  );
  return _menu(
    sampleShoppingItem(
      id: 'sample-long-name',
      name: name,
      category: openSampleItem.category,
      quantity: openSampleItem.quantity,
      unitKey: openSampleItem.unitKey,
    ),
  );
}
