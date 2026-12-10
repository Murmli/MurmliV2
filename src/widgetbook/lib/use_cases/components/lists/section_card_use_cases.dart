import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/lists/section_card.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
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
          icon: Icons.brightness_auto_outlined,
          title: translations.system,
          onTap: () {},
        ),
        ListEntry(
          icon: Icons.light_mode_outlined,
          title: translations.light,
          isSelected: true,
          onTap: () {},
        ),
        ListEntry(
          icon: Icons.dark_mode_outlined,
          title: translations.dark,
          onTap: () {},
        ),
      ],
    ),
  );
}
