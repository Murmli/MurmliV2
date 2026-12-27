import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _card(
  BuildContext context,
  List<ShoppingItem> items, {
  List<ShoppingListMember> changedBy = const [],
}) {
  final colors = context.colors;
  return SingleChildScrollView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.large),
        boxShadow: colors.cardShadow,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: 6,
          end: AppSpacing.space16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, item) in items.indexed)
              ShoppingItemRow(
                key: ValueKey(item.id),
                item: item,
                showDivider: index > 0,
                onToggleChecked: () {},
                onOpenMenu: () {},
                onEdit: () {},
                onDelete: () => Future.value(false),
                lastChangedBy: changedBy.isEmpty
                    ? null
                    : changedBy[index % changedBy.length],
              ),
          ],
        ),
      ),
    ),
  );
}

@widgetbook.UseCase(
  name: 'Open',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget openShoppingItemRow(BuildContext context) {
  final name = context.knobs.string(
    label: 'Name',
    initialValue: openSampleItem.name,
  );
  final quantity = context.knobs.object.dropdown<double?>(
    label: 'Quantity',
    options: const [null, 1, 1.5, 200, 0.125],
    initialOption: openSampleItem.quantity,
    labelBuilder: (value) => value == null ? 'none' : '$value',
  );
  final unitKey = context.knobs.object.dropdown<String?>(
    label: 'Unit',
    options: const [null, 'gram', 'kilogram', 'liter', 'piece', 'bunch'],
    initialOption: openSampleItem.unitKey,
    labelBuilder: (value) => value ?? 'none',
  );
  return _card(context, [
    sampleShoppingItem(
      id: openSampleItem.id,
      name: name,
      category: openSampleItem.category,
      quantity: quantity,
      unitKey: unitKey,
    ),
  ]);
}

@widgetbook.UseCase(
  name: 'With recipe',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget withRecipeShoppingItemRow(BuildContext context) =>
    _card(context, [recipeSampleItem]);

@widgetbook.UseCase(
  name: 'Quantity formats',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget quantityFormatsShoppingItemRow(BuildContext context) =>
    _card(context, quantityFormatSamples);

@widgetbook.UseCase(
  name: 'Long name',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget longNameShoppingItemRow(BuildContext context) {
  final name = context.knobs.string(
    label: 'Name',
    initialValue: sampleLongName,
  );
  return _card(context, [
    sampleShoppingItem(
      id: longNameSampleItem.id,
      name: name,
      category: longNameSampleItem.category,
      quantity: longNameSampleItem.quantity,
      unitKey: longNameSampleItem.unitKey,
    ),
  ]);
}

@widgetbook.UseCase(
  name: 'Checked',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget checkedShoppingItemRow(BuildContext context) =>
    _card(context, [checkedSampleItem]);

@widgetbook.UseCase(
  name: 'Changed by others',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget changedByOthersShoppingItemRow(BuildContext context) => _card(
  context,
  _changedSamples,
  changedBy: sampleMembers(maxSampleMemberCount).skip(1).toList(),
);

@widgetbook.UseCase(
  name: 'Changed by others, large text',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget changedByOthersLargeTextShoppingItemRow(BuildContext context) =>
    _withLargeText(
      context,
      (context) => _card(
        context,
        _changedSamples,
        changedBy: sampleMembers(maxSampleMemberCount).skip(1).toList(),
      ),
    );

final _changedSamples = [
  ...quantityFormatSamples,
  sampleShoppingItem(id: 'sample-no-quantity', name: 'Tomaten'),
  longNameSampleItem,
  checkedSampleItem,
];

@widgetbook.UseCase(
  name: 'Large text',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget largeTextShoppingItemRow(BuildContext context) =>
    _withLargeText(context, (context) => _card(context, quantityFormatSamples));

Widget _withLargeText(BuildContext context, WidgetBuilder builder) =>
    MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(
          context.knobs.double.slider(
            label: 'Text scale',
            initialValue: 2,
            min: 1,
            max: 3,
          ),
        ),
      ),
      child: Builder(builder: builder),
    );
