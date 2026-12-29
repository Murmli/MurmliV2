import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/foundations/app_symbols.dart';

enum OnboardingFeature {
  assistant(Symbols.auto_awesome_rounded),
  calories(Symbols.local_fire_department_rounded),
  shopping(Symbols.shopping_cart_rounded),
  planning(Symbols.calendar_today_rounded);

  const OnboardingFeature(this.icon);

  final IconData icon;

  String title(Translations translations) {
    final features = translations.onboarding.features;
    return switch (this) {
      assistant => features.assistant.title,
      calories => features.calories.title,
      shopping => features.shopping.title,
      planning => features.planning.title,
    };
  }

  String subtitle(Translations translations) {
    final features = translations.onboarding.features;
    return switch (this) {
      assistant => features.assistant.subtitle,
      calories => features.calories.subtitle,
      shopping => features.shopping.subtitle,
      planning => features.planning.subtitle,
    };
  }
}
