import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_section_rows.dart';
import 'package:app/app/ui_kit/components/sections/card_sliver.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _sectionRows(List<ShoppingItem> items, CardSliverVariant variant) =>
    CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
          sliver: ShoppingSectionRows(
            items: items,
            isExpanded: true,
            variant: variant,
            actions: (
              onToggleChecked: (_) {},
              onOpenMenu: (_) {},
              onEdit: (_) {},
              onDelete: (_) => Future.value(false),
            ),
          ),
        ),
      ],
    );

@widgetbook.UseCase(
  name: 'Elevated',
  type: ShoppingSectionRows,
  path: '[Features]/Shopping list/Sections',
)
Widget elevatedShoppingSectionRows(BuildContext context) =>
    _sectionRows(vegetableSectionSamples, CardSliverVariant.elevated);

@widgetbook.UseCase(
  name: 'Tinted',
  type: ShoppingSectionRows,
  path: '[Features]/Shopping list/Sections',
)
Widget tintedShoppingSectionRows(BuildContext context) =>
    _sectionRows(checkedSectionSamples, CardSliverVariant.tinted);
