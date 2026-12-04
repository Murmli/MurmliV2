import 'package:material_ui/material_ui.dart';

import '../foundations/app_colors.dart';
import '../foundations/app_spacing.dart';

enum IconTileSize {
  small(edge: 40, radius: AppRadius.iconTile, iconSize: 22),
  medium(edge: 48, radius: AppRadius.medium, iconSize: 24),
  large(edge: 64, radius: AppRadius.card, iconSize: 30);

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

class IconTile extends StatelessWidget {
  const IconTile({
    required this.icon,
    this.tone = IconTileTone.brand,
    this.size = IconTileSize.small,
    super.key,
  });

  final IconData icon;
  final IconTileTone tone;
  final IconTileSize size;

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
        borderRadius: BorderRadius.circular(size.radius),
      ),
      child: Icon(icon, size: size.iconSize, color: foreground),
    );
  }
}
