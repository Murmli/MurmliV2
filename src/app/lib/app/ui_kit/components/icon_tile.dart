import 'package:material_ui/material_ui.dart';

import '../foundations/app_colors.dart';
import '../foundations/app_spacing.dart';

enum IconTileSize {
  small(edge: 40, radius: AppRadius.small, iconSize: AppIconSize.medium),
  medium(edge: 48, radius: AppRadius.medium, iconSize: AppIconSize.medium),
  large(edge: 64, radius: AppRadius.large, iconSize: AppIconSize.large);

  const IconTileSize({
    required this.edge,
    required this.radius,
    required this.iconSize,
  });

  final double edge;
  final double radius;
  final double iconSize;
}

enum IconTileTone { brand, neutral, destructive }

enum IconTileShape { roundedSquare, circle }

class IconTile extends StatelessWidget {
  const IconTile({
    required this.icon,
    this.tone = IconTileTone.brand,
    this.size = IconTileSize.small,
    this.shape = IconTileShape.roundedSquare,
    super.key,
  });

  final IconData icon;
  final IconTileTone tone;
  final IconTileSize size;
  final IconTileShape shape;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (background, foreground) = switch (tone) {
      IconTileTone.brand => (colors.primarySoft, colors.primaryText),
      IconTileTone.neutral => (colors.surfaceSecondary, colors.inkSecondary),
      IconTileTone.destructive => (colors.categoryRedSoft, colors.categoryRed),
    };
    return Container(
      width: size.edge,
      height: size.edge,
      decoration: BoxDecoration(
        color: background,
        borderRadius: switch (shape) {
          IconTileShape.roundedSquare => BorderRadius.circular(size.radius),
          IconTileShape.circle => BorderRadius.circular(size.edge / 2),
        },
      ),
      child: Icon(icon, size: size.iconSize, color: foreground),
    );
  }
}
