import 'package:app/app/ui_kit/components/lists/card_group.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Standard',
  type: CardGroup,
  path: '[Components]/Lists',
)
Widget standardCardGroup(BuildContext context) {
  final translations = context.t.settings.language;
  return SingleChildScrollView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: CardGroup(
      children: [
        ListEntry(
          icon: Icons.smartphone_outlined,
          title: translations.system,
          isSelected: true,
          onTap: () {},
        ),
        ListEntry(
          icon: Icons.translate,
          title: translations.german,
          onTap: () {},
        ),
        ListEntry(
          icon: Icons.translate,
          title: translations.english,
          onTap: () {},
        ),
      ],
    ),
  );
}

@widgetbook.UseCase(
  name: 'Feature',
  type: CardGroup,
  path: '[Components]/Lists',
)
Widget featureCardGroup(BuildContext context) {
  final features = context.t.onboarding.features;
  return SingleChildScrollView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: CardGroup(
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
    ),
  );
}
