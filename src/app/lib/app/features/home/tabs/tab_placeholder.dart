import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/icon_tile.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import '../home_tab.dart';

class TabPlaceholder extends StatelessWidget {
  const TabPlaceholder({required this.tab, super.key});

  final HomeTab tab;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.screenMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconTile(icon: tab.icon, size: IconTileSize.large),
            const SizedBox(height: AppSpacing.space16),
            Text(
              tab.title(context.t),
              style: TextTheme.of(context).titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space4),
            Text(
              context.t.home.comingSoon,
              style: TextTheme.of(context).bodyMedium
                  ?.copyWith(color: colors.inkSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
