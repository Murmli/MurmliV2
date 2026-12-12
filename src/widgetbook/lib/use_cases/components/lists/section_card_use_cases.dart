import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/lists/section_card.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: SectionCard,
  path: '[Components]/Lists',
)
Widget defaultSectionCard(BuildContext context) {
  final translations = context.t.settings.theme;
  return SingleChildScrollView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: SectionCard(
      title: translations.section,
      children: [
        ListEntry(
          icon: Symbols.brightness_auto_rounded,
          title: translations.system,
          onTap: () {},
        ),
        ListEntry(
          icon: Symbols.light_mode_rounded,
          title: translations.light,
          isSelected: true,
          onTap: () {},
        ),
        ListEntry(
          icon: Symbols.dark_mode_rounded,
          title: translations.dark,
          onTap: () {},
        ),
      ],
    ),
  );
}
