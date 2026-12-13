import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../app_language.dart';
import '../providers/account_settings_sync_provider.dart';
import '../providers/app_language_provider.dart';
import 'language_choice_sheet.dart';

class LanguageSection extends ConsumerWidget {
  const LanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t;
    final selectedLanguage = ref.watch(selectedAppLanguageProvider);
    return SectionCard(
      title: translations.settings.language.section,
      children: [
        ListEntry(
          icon: Symbols.translate_rounded,
          title: translations.settings.language.section,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.space4,
            children: [
              Text(
                appLanguageLabel(translations, selectedLanguage),
                style: TextStyle(color: context.colors.inkSecondary),
              ),
              const Icon(Symbols.chevron_right_rounded),
            ],
          ),
          onTap: () =>
              unawaited(_chooseLanguage(context, ref, selectedLanguage)),
        ),
      ],
    );
  }

  Future<void> _chooseLanguage(
    BuildContext context,
    WidgetRef ref,
    AppLanguage selectedLanguage,
  ) => showAppBottomSheet<void>(
    context,
    builder: (_, close) => LanguageChoiceSheet(
      selected: selectedLanguage,
      onSelected: (language) {
        unawaited(
          ref.read(accountSettingsSyncProvider.notifier).setLanguage(language),
        );
        close(null);
      },
    ),
  );
}
