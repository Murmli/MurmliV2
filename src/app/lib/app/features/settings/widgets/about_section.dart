import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/authentication/signed_in_account_provider.dart';
import '../../../ui_kit/components/compact_progress_indicator.dart';
import '../../../ui_kit/components/dialogs/message_dialog.dart';
import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../providers/app_version_provider.dart';
import '../providers/external_url_launcher_provider.dart';

const _supportAddress = 'support@murmli.de';

// RFC 6068 requires CRLF for line breaks in a mailto body.
const _mailLineBreak = '\r\n';

class AboutSection extends ConsumerWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t.settings.about;
    return SectionCard(
      title: translations.section,
      children: [
        ListEntry(
          icon: Symbols.mail_rounded,
          title: translations.feedback,
          subtitle: translations.feedbackDescription,
          trailing: const Icon(Symbols.chevron_right_rounded),
          onTap: () => unawaited(_sendFeedback(context, ref)),
        ),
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

  Future<void> _sendFeedback(BuildContext context, WidgetRef ref) async {
    final translations = context.t.settings.about;
    final launch = ref.read(externalUrlLauncherProvider);
    final accountId = ref.read(signedInAccountProvider)?.id;
    final subject = await ref
        .read(appVersionProvider.future)
        .then(
          (version) => translations.feedbackSubject(version: version),
          onError: (Object _) => translations.feedbackSubjectWithoutVersion,
        );
    final body = accountId == null
        ? null
        : '$_mailLineBreak$_mailLineBreak'
              '${translations.feedbackAccountId(id: accountId)}';
    final mail = Uri(
      scheme: 'mailto',
      path: _supportAddress,
      query: [
        'subject=${Uri.encodeComponent(subject)}',
        if (body != null) 'body=${Uri.encodeComponent(body)}',
      ].join('&'),
    );
    if (await _launchesWithoutError(launch, mail) || !context.mounted) {
      return;
    }
    final dialog = translations.feedbackFailedDialog;
    await showMessageDialog(
      context,
      icon: Symbols.mail_rounded,
      title: dialog.title,
      message: dialog.message(address: _supportAddress),
      confirmLabel: dialog.confirm,
    );
  }
}

Future<bool> _launchesWithoutError(ExternalUrlLauncher launch, Uri uri) async {
  try {
    return await launch(uri);
  } on Exception {
    return false;
  }
}

class _AppVersionText extends ConsumerWidget {
  const _AppVersionText();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(appVersionProvider)) {
      AsyncData(:final value) => Text(value),
      AsyncError() => Text(context.t.settings.about.versionUnavailable),
      _ => const CompactProgressIndicator(
        size: CompactProgressIndicatorSize.small,
      ),
    };
  }
}
