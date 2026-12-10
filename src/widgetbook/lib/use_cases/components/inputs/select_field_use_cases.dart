import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_label.dart';
import 'package:app/app/ui_kit/components/inputs/select_field.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _demo(
  BuildContext context, {
  required MarketCategory category,
  required String value,
}) => Padding(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: Align(
    alignment: AlignmentDirectional.topCenter,
    child: SelectField(
      label: context.t.shoppingList.editor.category,
      value: context.knobs.string(label: 'Value', initialValue: value),
      leading: CategoryTile(
        family: category.tileFamily,
        iconAsset: category.iconAsset,
        size: CategoryTileSize.row,
      ),
      onTap: () {},
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Default',
  type: SelectField,
  path: '[Components]/Inputs',
)
Widget defaultSelectField(BuildContext context) => _demo(
  context,
  category: MarketCategory.vegetables,
  value: marketCategoryLabel(context.t, MarketCategory.vegetables),
);

@widgetbook.UseCase(
  name: 'Long value',
  type: SelectField,
  path: '[Components]/Inputs',
)
Widget longValueSelectField(BuildContext context) => _demo(
  context,
  category: MarketCategory.grainsAndPasta,
  value:
      '${marketCategoryLabel(context.t, MarketCategory.grainsAndPasta)} · '
      '${marketCategoryLabel(context.t, MarketCategory.brothsAndSauces)} · '
      '${marketCategoryLabel(context.t, MarketCategory.householdGoods)}',
);
