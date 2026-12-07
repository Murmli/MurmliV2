import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/card_group.dart';
import '../../../ui_kit/components/lists/list_entry.dart';

class FeatureCard extends StatelessWidget {
  const FeatureCard({super.key});

  @override
  Widget build(BuildContext context) {
    final features = context.t.onboarding.features;
    return CardGroup(
      variant: CardGroupVariant.feature,
      children: [
        ListEntry(
          icon: Icons.auto_awesome,
          title: features.assistant.title,
          subtitle: features.assistant.subtitle,
        ),
        ListEntry(
          icon: Icons.local_fire_department_outlined,
          title: features.calories.title,
          subtitle: features.calories.subtitle,
        ),
        ListEntry(
          icon: Icons.shopping_cart_outlined,
          title: features.shopping.title,
          subtitle: features.shopping.subtitle,
        ),
        ListEntry(
          icon: Icons.calendar_today_outlined,
          title: features.planning.title,
          subtitle: features.planning.subtitle,
        ),
      ],
    );
  }
}
