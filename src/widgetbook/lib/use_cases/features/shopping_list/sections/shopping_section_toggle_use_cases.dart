import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_label.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_section_toggle.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingSectionToggle,
  path: '[Features]/Shopping list/Sections',
)
Widget defaultShoppingSectionToggle(BuildContext context) => Align(
  alignment: AlignmentDirectional.topStart,
  child: ValueDemo<bool>(
    key: const ValueKey('defaultShoppingSectionToggle'),
    initialValue: true,
    builder: (context, isExpanded, onChanged) {
      const category = MarketCategory.beverages;
      return ShoppingSectionToggle(
        leading: CategoryTile(
          family: category.tileFamily,
          iconAsset: category.iconAsset,
          size: CategoryTileSize.sectionHeader,
        ),
        label: context.t.shoppingList.categorySection(
          name: marketCategoryLabel(context.t, category),
          count: 3,
        ),
        isExpanded: isExpanded,
        onToggle: () => onChanged(!isExpanded),
      );
    },
  ),
);
