import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/ui_kit/components/sections/card_sliver.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _card(
  List<ShoppingItem> items, {
  List<ShoppingListMember?> changedBy = const [],
  bool isWaitingToSync = false,
}) => CustomScrollView(
  slivers: [
    SliverPadding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      sliver: CardSliver(
        variant: CardSliverVariant.elevated,
        inset: CardSliverInset.flush,
        sliver: SliverList.list(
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
                isWaitingToSync: isWaitingToSync,
              ),
          ],
        ),
      ),
    ),
  ],
);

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
  return _card([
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
    _card([recipeSampleItem]);

@widgetbook.UseCase(
  name: 'Quantity formats',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget quantityFormatsShoppingItemRow(BuildContext context) =>
    _card(quantityFormatSamples);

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
  return _card([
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
    _card([checkedSampleItem]);

@widgetbook.UseCase(
  name: 'Changed by others',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget changedByOthersShoppingItemRow(BuildContext context) => _card(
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
      _card(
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
  name: 'Only on this device',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget onlyOnDeviceShoppingItemRow(BuildContext context) => _card([
  sampleShoppingItem(id: 'sample-new', name: sampleRawText),
  openSampleItem,
], isWaitingToSync: true);

@widgetbook.UseCase(
  name: 'Waiting for the AI',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget awaitingAiShoppingItemRow(BuildContext context) =>
    _card([rawSampleItem]);

@widgetbook.UseCase(
  name: 'Both markers',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget bothMarkersShoppingItemRow(BuildContext context) => _bothMarkers();

@widgetbook.UseCase(
  name: 'Both markers, large text',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget bothMarkersLargeTextShoppingItemRow(BuildContext context) =>
    _withLargeText(context, _bothMarkers());

Widget _bothMarkers() => _card(
  [
    rawSampleItem,
    sampleShoppingItem(
      id: 'sample-raw-long',
      name: sampleLongName,
      quantity: 500,
      unitKey: 'gram',
      aiPending: true,
    ),
  ],
  changedBy: [null, sampleOtherMember],
  isWaitingToSync: true,
);

@widgetbook.UseCase(
  name: 'Large text',
  type: ShoppingItemRow,
  path: '[Features]/Shopping list/Items',
)
Widget largeTextShoppingItemRow(BuildContext context) =>
    _withLargeText(context, _card(quantityFormatSamples));

Widget _withLargeText(BuildContext context, Widget child) => MediaQuery(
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
  child: child,
);
