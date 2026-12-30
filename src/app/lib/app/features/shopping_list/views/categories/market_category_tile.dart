import 'package:material_ui/material_ui.dart';

import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../models/categories/market_category.dart';
import 'market_category_appearance.dart';

class MarketCategoryTile extends StatelessWidget {
  const MarketCategoryTile({
    required this.category,
    this.size = CategoryTileSize.row,
    super.key,
  });

  final MarketCategory category;
  final CategoryTileSize size;

  @override
  Widget build(BuildContext context) => CategoryTile(
    family: category.tileFamily,
    iconAsset: category.iconAsset,
    size: size,
  );
}
