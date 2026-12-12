import 'package:app/app/ui_kit/components/lists/card_group.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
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
          icon: Symbols.smartphone_rounded,
          title: translations.system,
          isSelected: true,
          onTap: () {},
        ),
        ListEntry(
          icon: Symbols.translate_rounded,
          title: translations.german,
          onTap: () {},
        ),
        ListEntry(
          icon: Symbols.translate_rounded,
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
    ),
  );
}
