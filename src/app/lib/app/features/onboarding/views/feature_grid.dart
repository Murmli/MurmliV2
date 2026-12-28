import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/tiles/feature_tile.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import 'onboarding_feature.dart';

class FeatureGrid extends StatelessWidget {
  const FeatureGrid({super.key});

  @override
  Widget build(BuildContext context) => Column(
    spacing: AppSpacing.space12,
    children: [
      for (var start = 0; start < OnboardingFeature.values.length; start += 2)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.space12,
            children: [
              for (final feature
                  in OnboardingFeature.values.skip(start).take(2))
                Expanded(
                  child: FeatureTile(
                    icon: feature.icon,
                    title: feature.title(context.t),
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}
