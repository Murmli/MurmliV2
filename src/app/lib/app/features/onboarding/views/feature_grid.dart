import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/tiles/feature_tile.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import '../../../ui_kit/foundations/app_symbols.dart';

class FeatureGrid extends StatelessWidget {
  const FeatureGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final features = context.t.onboarding.features;
    final rows = [
      [
        FeatureTile(
          icon: Symbols.auto_awesome_rounded,
          title: features.assistant.title,
        ),
        FeatureTile(
          icon: Symbols.local_fire_department_rounded,
          title: features.calories.title,
        ),
      ],
      [
        FeatureTile(
          icon: Symbols.shopping_cart_rounded,
          title: features.shopping.title,
        ),
        FeatureTile(
          icon: Symbols.calendar_today_rounded,
          title: features.planning.title,
        ),
      ],
    ];
    return Column(
      spacing: AppSpacing.space12,
      children: [
        for (final row in rows)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.space12,
              children: [for (final tile in row) Expanded(child: tile)],
            ),
          ),
      ],
    );
  }
}
