import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/crash_reporting/crash_reporting_provider.dart';
import '../../../ui_kit/components/lists/switch_entry.dart';
import '../providers/account_settings_sync_provider.dart';

class CrashReportingSwitch extends ConsumerWidget {
  const CrashReportingSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t.settings.crashReporting;
    return SwitchEntry(
      icon: Icons.bug_report_outlined,
      title: translations.send,
      subtitle: translations.description,
      value: ref.watch(crashReportingProvider),
      onChanged: (isEnabled) => unawaited(
        ref
            .read(accountSettingsSyncProvider.notifier)
            .setSendErrorReports(isEnabled),
      ),
    );
  }
}
