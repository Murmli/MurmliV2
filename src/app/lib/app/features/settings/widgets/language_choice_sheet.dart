import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/selectable_list_row.dart';
import '../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../app_language.dart';

String appLanguageLabel(Translations translations, AppLanguage language) {
  final languageTranslations = translations.settings.language;
  return switch (language) {
    AppLanguage.system => languageTranslations.system,
    AppLanguage.german => languageTranslations.german,
    AppLanguage.english => languageTranslations.english,
  };
}

class LanguageChoiceSheet extends StatelessWidget {
  const LanguageChoiceSheet({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final AppLanguage selected;
  final ValueChanged<AppLanguage> onSelected;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    return BottomSheetFrame(
      title: translations.settings.language.section,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, language) in AppLanguage.values.indexed) ...[
            if (index > 0) const Divider(),
            SelectableListRow(
              title: appLanguageLabel(translations, language),
              isSelected: language == selected,
              onTap: () => onSelected(language),
            ),
          ],
        ],
      ),
    );
  }
}
