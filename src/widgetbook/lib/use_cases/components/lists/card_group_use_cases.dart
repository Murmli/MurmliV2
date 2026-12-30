import 'package:app/app/features/onboarding/views/onboarding_feature.dart';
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
  name: 'Single entry',
  type: CardGroup,
  path: '[Components]/Lists',
)
Widget singleEntryCardGroup(BuildContext context) {
  return SingleChildScrollView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: CardGroup(
      children: [
        ListEntry(
          icon: Symbols.translate_rounded,
          title: context.t.settings.language.german,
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
  return SingleChildScrollView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: CardGroup(
      variant: CardGroupVariant.feature,
      children: [
        for (final feature in OnboardingFeature.values)
          ListEntry(
            icon: feature.icon,
            title: feature.title(context.t),
            subtitle: feature.subtitle(context.t),
          ),
      ],
    ),
  );
}
