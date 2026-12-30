import 'package:app/app/features/shopping_list/views/items/shopping_item_amount.dart';
import 'package:app/app/ui_kit/components/lists/record_markers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingItemAmount,
  path: '[Features]/Shopping list/Items',
)
Widget defaultShoppingItemAmount(BuildContext context) => Center(
  child: ShoppingItemAmount(
    quantity: context.knobs.stringOrNull(
      label: 'Quantity',
      initialValue: '1,5 l',
    ),
    isChecked: context.knobs.boolean(label: 'Checked'),
    isStacked: context.knobs.boolean(label: 'Below the name'),
    lastChangedBy:
        context.knobs.boolean(label: 'Changed by another', initialValue: true)
        ? sampleOtherMember
        : null,
    markers: {
      for (final marker in RecordMarker.values)
        if (context.knobs.boolean(label: marker.name)) marker,
    },
    onTap: () {},
  ),
);
