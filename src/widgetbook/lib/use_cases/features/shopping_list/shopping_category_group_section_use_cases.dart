import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/categories/shopping_category_group.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_category_group_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingCategoryGroupSection,
  path: '[Features]/Shopping list/Sections',
)
Widget defaultShoppingCategoryGroupSection(BuildContext context) =>
    CustomScrollView(
      slivers: [
        ShoppingCategoryGroupSection(
          group: ShoppingCategoryGroup(
            category: MarketCategory.vegetables,
            items: vegetableSectionSamples,
          ),
          onToggleChecked: (_) {},
          onOpenMenu: (_) {},
          onEdit: (_) {},
          onDelete: (_) => Future.value(false),
        ),
      ],
    );
