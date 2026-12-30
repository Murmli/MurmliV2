import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Families',
  type: CategoryTile,
  path: '[Components]/Tiles',
)
Widget familiesCategoryTile(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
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
  child: SpecimenWrap(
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
  name: 'Symbol',
  type: CategoryTile,
  path: '[Components]/Tiles',
)
Widget symbolCategoryTile(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
    children: [
      for (final size in CategoryTileSize.values)
        StateCell(
          label: size.name,
          child: CategoryTile.symbol(
            family: CategoryTileFamily.green,
            symbol: Symbols.check_rounded,
            size: size,
          ),
        ),
    ],
  ),
);
