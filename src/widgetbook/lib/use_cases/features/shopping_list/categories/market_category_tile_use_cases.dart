import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_label.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'All categories',
  type: MarketCategoryTile,
  path: '[Features]/Shopping list/Categories',
)
Widget allMarketCategoryTiles(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
    children: [
      for (final category in MarketCategory.values)
        StateCell(
          label: marketCategoryLabel(context.t, category),
          child: MarketCategoryTile(category: category),
        ),
    ],
  ),
);
