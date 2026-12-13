import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

enum CategoryTileFamily {
  green,
  yellow,
  teal,
  red,
  brown,
  blue,
  cyan,
  indigo,
  pink,
  slate,
  lime,
  purple;

  Color foreground(AppColors colors) => switch (this) {
    CategoryTileFamily.green => colors.categoryGreen,
    CategoryTileFamily.yellow => colors.categoryYellow,
    CategoryTileFamily.teal => colors.categoryTeal,
    CategoryTileFamily.red => colors.categoryRed,
    CategoryTileFamily.brown => colors.categoryBrown,
    CategoryTileFamily.blue => colors.categoryBlue,
    CategoryTileFamily.cyan => colors.categoryCyan,
    CategoryTileFamily.indigo => colors.categoryIndigo,
    CategoryTileFamily.pink => colors.categoryPink,
    CategoryTileFamily.slate => colors.categorySlate,
    CategoryTileFamily.lime => colors.categoryLime,
    CategoryTileFamily.purple => colors.categoryPurple,
  };

  Color background(AppColors colors) => switch (this) {
    CategoryTileFamily.green => colors.categoryGreenSoft,
    CategoryTileFamily.yellow => colors.categoryYellowSoft,
    CategoryTileFamily.teal => colors.categoryTealSoft,
    CategoryTileFamily.red => colors.categoryRedSoft,
    CategoryTileFamily.brown => colors.categoryBrownSoft,
    CategoryTileFamily.blue => colors.categoryBlueSoft,
    CategoryTileFamily.cyan => colors.categoryCyanSoft,
    CategoryTileFamily.indigo => colors.categoryIndigoSoft,
    CategoryTileFamily.pink => colors.categoryPinkSoft,
    CategoryTileFamily.slate => colors.categorySlateSoft,
    CategoryTileFamily.lime => colors.categoryLimeSoft,
    CategoryTileFamily.purple => colors.categoryPurpleSoft,
  };
}

enum CategoryTileSize {
  sectionHeader(
    edge: 24,
    radius: AppRadius.extraSmall,
    iconSize: AppIconSize.extraSmall,
  ),
  row(edge: 36, radius: AppRadius.small, iconSize: AppIconSize.small),
  alternative(edge: 40, radius: AppRadius.small, iconSize: AppIconSize.medium),
  menuHeader(edge: 44, radius: AppRadius.small, iconSize: AppIconSize.medium),
  grid(edge: 48, radius: AppRadius.medium, iconSize: AppIconSize.large);

  const CategoryTileSize({
    required this.edge,
    required this.radius,
    required this.iconSize,
  });

  final double edge;
  final double radius;
  final double iconSize;
}

class CategoryTile extends StatelessWidget {
  const CategoryTile({
    required this.family,
    required this.iconAsset,
    this.size = CategoryTileSize.row,
    super.key,
  });

  final CategoryTileFamily family;
  final String iconAsset;
  final CategoryTileSize size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: Container(
        width: size.edge,
        height: size.edge,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: family.background(colors),
          borderRadius: BorderRadius.circular(size.radius),
        ),
        child: SvgPicture.asset(
          iconAsset,
          width: size.iconSize,
          height: size.iconSize,
          colorFilter: ColorFilter.mode(
            family.foreground(colors),
            BlendMode.srcIn,
          ),
        ),
      ),
    );
  }
}
