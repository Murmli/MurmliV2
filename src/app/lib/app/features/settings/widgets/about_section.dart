import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../providers/app_version_provider.dart';

class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    final translations = context.t.settings.about;
    return SectionCard(
      title: translations.section,
      children: [
        ListEntry(
          icon: Icons.info_outline,
          title: translations.version,
          trailing: const _AppVersionText(),
        ),
        ListEntry(
          icon: Icons.description_outlined,
          title: translations.licenses,
          trailing: const Icon(Icons.chevron_right),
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
      _ => const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(),
      ),
    };
  }
}
