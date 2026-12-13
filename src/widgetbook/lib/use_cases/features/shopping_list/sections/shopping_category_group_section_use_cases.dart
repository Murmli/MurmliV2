import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/categories/shopping_category_group.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_category_group_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class _CategoryGroupSectionDemo extends StatefulWidget {
  const _CategoryGroupSectionDemo({required this.startsExpanded});

  final bool startsExpanded;

  @override
  State<_CategoryGroupSectionDemo> createState() =>
      _CategoryGroupSectionDemoState();
}

class _CategoryGroupSectionDemoState extends State<_CategoryGroupSectionDemo> {
  late var _isExpanded = widget.startsExpanded;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      ShoppingCategoryGroupSection(
        group: ShoppingCategoryGroup(
          category: MarketCategory.vegetables,
          items: vegetableSectionSamples,
        ),
        isExpanded: _isExpanded,
        onToggleSection: () => setState(() => _isExpanded = !_isExpanded),
        onToggleChecked: (_) {},
        onOpenMenu: (_) {},
        onEdit: (_) {},
        onDelete: (_) => Future.value(false),
      ),
    ],
  );
}

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingCategoryGroupSection,
  path: '[Features]/Shopping list/Sections',
)
Widget defaultShoppingCategoryGroupSection(BuildContext context) =>
    const _CategoryGroupSectionDemo(startsExpanded: true);

@widgetbook.UseCase(
  name: 'Collapsed',
  type: ShoppingCategoryGroupSection,
  path: '[Features]/Shopping list/Sections',
)
Widget collapsedShoppingCategoryGroupSection(BuildContext context) =>
    const _CategoryGroupSectionDemo(startsExpanded: false);
