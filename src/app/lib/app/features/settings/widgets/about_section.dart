import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../providers/app_version_provider.dart';
import 'settings_progress_indicator.dart';

class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    final translations = context.t.settings.about;
    return SectionCard(
      title: translations.section,
      children: [
        ListEntry(
          icon: Symbols.info_rounded,
          title: translations.version,
          trailing: const _AppVersionText(),
        ),
        ListEntry(
          icon: Symbols.description_rounded,
          title: translations.licenses,
          trailing: const Icon(Symbols.chevron_right_rounded),
          onTap: () => showLicensePage(context: context),
        ),
      ],
    );
  }
}

class _AppVersionText extends ConsumerWidget {
  const _AppVersionText();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(appVersionProvider)) {
      AsyncData(:final value) => Text(value),
      AsyncError() => Text(context.t.settings.about.versionUnavailable),
      _ => const SettingsProgressIndicator(),
    };
  }
}
