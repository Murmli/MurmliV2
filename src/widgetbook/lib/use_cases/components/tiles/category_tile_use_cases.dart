import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Families',
  type: CategoryTile,
  path: '[Components]/Tiles',
)
Widget familiesCategoryTile(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: Wrap(
    spacing: AppSpacing.space16,
    runSpacing: AppSpacing.space16,
    children: [
      for (final family in CategoryTileFamily.values)
        StateCell(
          label: family.name,
          child: CategoryTile(
            family: family,
            iconAsset: MarketCategory.values
                .firstWhere((category) => category.tileFamily == family)
                .iconAsset,
            size: CategoryTileSize.grid,
          ),
        ),
    ],
  ),
);

@widgetbook.UseCase(
  name: 'Sizes',
  type: CategoryTile,
  path: '[Components]/Tiles',
)
Widget sizesCategoryTile(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: Wrap(
    spacing: AppSpacing.space16,
    runSpacing: AppSpacing.space16,
    children: [
      for (final size in CategoryTileSize.values)
        StateCell(
          label: size.name,
          child: CategoryTile(
            family: MarketCategory.vegetables.tileFamily,
            iconAsset: MarketCategory.vegetables.iconAsset,
            size: size,
          ),
        ),
    ],
  ),
);

@widgetbook.UseCase(
  name: 'Checked',
  type: CategoryTile,
  path: '[Components]/Tiles',
)
Widget checkedCategoryTile(BuildContext context) => Center(
  child: _TogglingCategoryTile(
    isChecked: context.knobs.boolean(label: 'Checked', initialValue: true),
  ),
);

class _TogglingCategoryTile extends StatefulWidget {
  const _TogglingCategoryTile({required this.isChecked});

  final bool isChecked;

  @override
  State<_TogglingCategoryTile> createState() => _TogglingCategoryTileState();
}

class _TogglingCategoryTileState extends State<_TogglingCategoryTile> {
  late bool _isChecked = widget.isChecked;

  @override
  void didUpdateWidget(_TogglingCategoryTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isChecked != widget.isChecked) {
      _isChecked = widget.isChecked;
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => _isChecked = !_isChecked),
    child: CategoryTile(
      family: MarketCategory.dairy.tileFamily,
      iconAsset: MarketCategory.dairy.iconAsset,
      isChecked: _isChecked,
      size: CategoryTileSize.grid,
    ),
  );
}
