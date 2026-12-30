import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/inputs/theme_mode_toggle.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import '../providers/theme_mode_provider.dart';

class ThemeSection extends ConsumerWidget {
  const ThemeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t.settings.theme;
    return SectionCard(
      title: translations.section,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space16,
            vertical: AppSpacing.space12,
          ),
          child: ThemeModeToggle(
            value: ref.watch(appThemeModeProvider),
            onChanged: (themeMode) => unawaited(
              ref.read(appThemeModeProvider.notifier).select(themeMode),
            ),
            lightLabel: translations.light,
            systemLabel: translations.system,
            darkLabel: translations.dark,
          ),
        ),
      ],
    );
  }
}
