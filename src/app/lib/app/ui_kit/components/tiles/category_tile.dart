import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';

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
  row(edge: 36, radius: 12, iconSize: 20),
  alternative(edge: 40, radius: 13, iconSize: 22),
  menuHeader(edge: 44, radius: 14, iconSize: 24),
  grid(edge: 48, radius: 15, iconSize: 26);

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
    this.isChecked = false,
    this.size = CategoryTileSize.row,
    super.key,
  });

  final CategoryTileFamily family;
  final String iconAsset;
  final bool isChecked;
  final CategoryTileSize size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duration = AppMotion.short(context);
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.curve,
        width: size.edge,
        height: size.edge,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isChecked ? colors.onTarget : family.background(colors),
          borderRadius: BorderRadius.circular(size.radius),
        ),
        child: AnimatedSwitcher(
          duration: duration,
          child: isChecked
              ? Icon(
                  Icons.check_rounded,
                  key: const ValueKey('checked'),
                  size: size.iconSize,
                  color: colors.surface,
                )
              : SvgPicture.asset(
                  iconAsset,
                  key: const ValueKey('category'),
                  width: size.iconSize,
                  height: size.iconSize,
                  colorFilter: ColorFilter.mode(
                    family.foreground(colors),
                    BlendMode.srcIn,
                  ),
                ),
        ),
      ),
    );
  }
}
