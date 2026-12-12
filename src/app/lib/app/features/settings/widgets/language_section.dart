import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../app_language.dart';
import '../providers/account_settings_sync_provider.dart';
import '../providers/app_language_provider.dart';

class LanguageSection extends ConsumerWidget {
  const LanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t.settings.language;
    final selectedLanguage = ref.watch(selectedAppLanguageProvider);
    return SectionCard(
      title: translations.section,
      children: [
        for (final language in AppLanguage.values)
          ListEntry(
            icon: switch (language) {
              AppLanguage.system => Symbols.smartphone_rounded,
              AppLanguage.german ||
              AppLanguage.english => Symbols.translate_rounded,
            },
            title: switch (language) {
              AppLanguage.system => translations.system,
              AppLanguage.german => translations.german,
              AppLanguage.english => translations.english,
            },
            isSelected: language == selectedLanguage,
            onTap: () => unawaited(
              ref
                  .read(accountSettingsSyncProvider.notifier)
                  .setLanguage(language),
            ),
          ),
      ],
    );
  }
}
