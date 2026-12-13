import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/card_group.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/foundations/app_symbols.dart';

class FeatureCard extends StatelessWidget {
  const FeatureCard({super.key});

  @override
  Widget build(BuildContext context) {
    final features = context.t.onboarding.features;
    return CardGroup(
      variant: CardGroupVariant.feature,
      children: [
        ListEntry(
          icon: Symbols.auto_awesome_rounded,
          title: features.assistant.title,
          subtitle: features.assistant.subtitle,
        ),
        ListEntry(
          icon: Symbols.local_fire_department_rounded,
          title: features.calories.title,
          subtitle: features.calories.subtitle,
        ),
        ListEntry(
          icon: Symbols.shopping_cart_rounded,
          title: features.shopping.title,
          subtitle: features.shopping.subtitle,
        ),
        ListEntry(
          icon: Symbols.calendar_today_rounded,
          title: features.planning.title,
          subtitle: features.planning.subtitle,
        ),
      ],
    );
  }
}
