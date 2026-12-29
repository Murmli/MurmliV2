import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/card_group.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import 'onboarding_feature.dart';

class FeatureCard extends StatelessWidget {
  const FeatureCard({super.key});

  @override
  Widget build(BuildContext context) => CardGroup(
    variant: CardGroupVariant.feature,
    children: [
      for (final feature in OnboardingFeature.values)
        ListEntry(
          icon: feature.icon,
          title: feature.title(context.t),
          subtitle: feature.subtitle(context.t),
        ),
    ],
  );
}
