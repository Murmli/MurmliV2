import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../icon_tile.dart';

class FeatureTile extends StatelessWidget {
  const FeatureTile({required this.icon, required this.title, super.key});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.large),
        boxShadow: colors.cardShadow,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(AppSpacing.space12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.space8,
          children: [
            IconTile(icon: icon),
            Text(title, style: TextTheme.of(context).titleSmall),
          ],
        ),
      ),
    );
  }
}
